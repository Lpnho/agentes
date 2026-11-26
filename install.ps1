#Requires -Version 7
<#
.SYNOPSIS
    Instalação completa do ambiente de agentes: ai-memory, regras globais e skills.
.DESCRIPTION
    1. ai-memory: baixa e instala pelo instalador oficial (akitaonrails/ai-memory, confere SHA-256)
       se ainda não existir; restaura um backup de memória se informado; roda `ai-memory setup`
       só para os agentes de $agentesAiMemory.
    2. Copia regras/GLOBAL.md para o arquivo de instruções global de cada agente
       (backup .bak-<data> do anterior quando ele difere) e espelha no ai-memory
       (página global profile/preferencias_codigo.md).
    3. Instala as skills de skills/ via `npx skills add` (fonte em ~/.agents/skills, links por agente).
    4. Instala as skills de terceiros de skills-terceiros.txt que ainda não existem.
    Roda em Windows, Linux e macOS (PowerShell 7+). Idempotente.
.EXAMPLE
    ./install.ps1                                        # instala tudo
    ./install.ps1 -RestaurarMemoria ./memoria.tar.gz     # instala tudo e restaura as memórias
    ./install.ps1 -ExportarMemoria ./memoria.tar.gz      # (máquina antiga) gera o backup das memórias e sai
    ./install.ps1 -Verificar                             # só confere se as cópias batem com regras/GLOBAL.md
    ./install.ps1 -SoRegras                              # só as regras globais
    ./install.ps1 -SemAiMemory                           # tudo menos o ai-memory
#>
[CmdletBinding()]
param(
    [switch]$Verificar,
    [switch]$SoRegras,
    [switch]$SemAiMemory,
    [string]$RestaurarMemoria,
    [string]$ExportarMemoria
)

$ErrorActionPreference = 'Stop'

$fonte = Join-Path $PSScriptRoot 'regras/GLOBAL.md'
$listaTerceiros = Join-Path $PSScriptRoot 'skills-terceiros.txt'
$agentesSkills = @('claude-code', 'antigravity-cli', 'gemini-cli', 'codex', 'opencode', 'github-copilot')
$agentesAiMemory = @('claude-code', 'antigravity-cli', 'codex', 'open-code', 'copilot-cli')
$destinos = @(
    '.claude/CLAUDE.md'
    '.gemini/GEMINI.md'
    '.codex/AGENTS.md'
    '.config/opencode/AGENTS.md'
    '.copilot/copilot-instructions.md'
) | ForEach-Object { Join-Path $HOME $_ }

$urlAiMemory = 'https://github.com/akitaonrails/ai-memory/releases/latest/download'
$paginaRegras = 'profile/preferencias_codigo.md'

$relatorio = [System.Text.StringBuilder]::new()

function Add-Linha([string]$texto) { [void]$relatorio.AppendLine($texto) }

function Add-Falha([string]$titulo, $saida) {
    Add-Linha "  FALHOU    $titulo"
    Add-Linha (($saida | Select-Object -Last 8 | Out-String).TrimEnd())
}

# Roda um executável com a saída redirecionada para arquivo, não para pipe: o `ai-memory setup`
# (re)inicia o servidor, que herda os handles; com pipe (`2>&1`) o script esperaria para sempre.
function Invoke-ComLog([string]$exe, [string[]]$argumentos) {
    $log = [System.IO.Path]::GetTempFileName()
    $comAspas = $argumentos | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }
    $processo = Start-Process -FilePath $exe -ArgumentList $comAspas -NoNewWindow -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $processo.WaitForExit()
    $saida = @(Get-Content $log, "$log.err" -ErrorAction SilentlyContinue)
    Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Codigo = $processo.ExitCode; Saida = $saida }
}

function Get-HashOuNulo([string]$caminho) {
    if (-not (Test-Path $caminho)) { return $null }
    return (Get-FileHash $caminho -Algorithm SHA256).Hash
}

function Get-AiMemoryExe {
    $comando = Get-Command ai-memory -ErrorAction SilentlyContinue
    if ($comando) { return $comando.Source }
    $padrao = if ($IsWindows) {
        Join-Path $env:LOCALAPPDATA 'Programs/ai-memory/ai-memory.exe'
    } else {
        Join-Path $HOME '.local/bin/ai-memory'
    }
    if (Test-Path $padrao) { return $padrao }
    return $null
}

function Install-AiMemoryBinario {
    $saida = if ($IsWindows) {
        $script = Invoke-RestMethod "$urlAiMemory/install.ps1"
        & ([scriptblock]::Create($script)) *>&1
    } else {
        & sh -c "curl -fsSL '$urlAiMemory/install.sh' | sh" 2>&1
    }
    $exe = Get-AiMemoryExe
    if ($null -eq $exe) {
        Add-Falha 'download/instalação do ai-memory' $saida
        return $null
    }
    Add-Linha "  instalado $exe"
    return $exe
}

function Restore-Memoria([string]$exe) {
    $restore = Invoke-ComLog $exe @('restore', '--from', $RestaurarMemoria)
    if ($restore.Codigo -ne 0) {
        Add-Falha "restore de $RestaurarMemoria (data dir já tem dados? restaure à mão com --force se for o caso)" $restore.Saida
        return
    }
    Add-Linha "  restaurado $RestaurarMemoria"
}

function Install-AiMemory {
    $exe = Get-AiMemoryExe
    if ($null -ne $exe) {
        Add-Linha "  já existe $exe"
    } else {
        $exe = Install-AiMemoryBinario
    }
    if ($null -eq $exe) { return $null }

    if ($RestaurarMemoria) { Restore-Memoria $exe }

    $argumentosAgentes = $agentesAiMemory | ForEach-Object { '--agent', $_ }
    $setup = Invoke-ComLog $exe (@('setup', '--yes') + $argumentosAgentes)
    if ($setup.Codigo -ne 0) {
        Add-Falha 'ai-memory setup' $setup.Saida
        return $exe
    }
    Add-Linha "  setup ok  ($($agentesAiMemory -join ', '))"
    return $exe
}

function Sync-Regras([string]$hashFonte) {
    $carimbo = Get-Date -Format 'yyyyMMdd-HHmmss'
    foreach ($destino in $destinos) {
        $hashDestino = Get-HashOuNulo $destino
        if ($hashDestino -eq $hashFonte) {
            Add-Linha "  ok        $destino"
            continue
        }
        if ($Verificar) {
            $estado = if ($null -eq $hashDestino) { 'ausente' } else { 'DIVERGE' }
            Add-Linha "  $($estado.PadRight(9)) $destino"
            continue
        }
        if ($null -ne $hashDestino) {
            Copy-Item $destino "$destino.bak-$carimbo"
        }
        New-Item -ItemType Directory -Force (Split-Path $destino) | Out-Null
        Copy-Item $fonte $destino -Force
        Add-Linha "  copiado   $destino"
    }
}

function Sync-RegrasAiMemory([string]$exe) {
    $saida = Get-Content $fonte -Raw | & $exe write-page --workspace default --project _global `
        --path $paginaRegras --kind rule --pinned --tag coding-standards --tag architecture --tag rules --body - 2>&1
    if ($LASTEXITCODE -ne 0) {
        Add-Falha "ai-memory $paginaRegras" $saida
        return
    }
    Add-Linha "  espelhado ai-memory _global/$paginaRegras"
}

function Invoke-SkillsAdd([string]$origem, [string[]]$skills) {
    $saida = & npx -y skills@latest add $origem -g -s @skills -a @agentesSkills -y 2>&1
    if ($LASTEXITCODE -ne 0) {
        Add-Falha "$origem ($($skills -join ', '))" $saida
        return
    }
    Add-Linha "  ok        $origem ($($skills -join ', '))"
}

function Install-Skills {
    if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
        Add-Linha '  npx não encontrado: instale o Node.js (https://nodejs.org) e rode de novo.'
        return
    }

    $proprias = Get-ChildItem (Join-Path $PSScriptRoot 'skills') -Directory | ForEach-Object Name
    Invoke-SkillsAdd $PSScriptRoot $proprias

    if (-not (Test-Path $listaTerceiros)) { return }
    $instaladas = Join-Path $HOME '.agents/skills'
    foreach ($linha in Get-Content $listaTerceiros) {
        $linha = $linha.Trim()
        if ($linha -eq '' -or $linha.StartsWith('#')) { continue }
        $origem, $skills = $linha -split '\s+'
        $faltando = @($skills | Where-Object { -not (Test-Path (Join-Path $instaladas $_)) })
        if ($faltando.Count -eq 0) {
            Add-Linha "  já existe $origem ($($skills -join ', '))"
            continue
        }
        Invoke-SkillsAdd $origem $faltando
    }
}

function Export-Memoria {
    $exe = Get-AiMemoryExe
    if ($null -eq $exe) { throw 'ai-memory não encontrado nesta máquina; nada para exportar.' }
    & $exe backup --to $ExportarMemoria
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Backup gerado em $ExportarMemoria. Contém memórias pessoais: não versione no git."
}

# --- validação dos argumentos ---
if (-not (Test-Path $fonte)) { throw "Fonte não encontrada: $fonte" }
if ($RestaurarMemoria -and -not (Test-Path $RestaurarMemoria)) { throw "Backup não encontrado: $RestaurarMemoria" }
if ($RestaurarMemoria) { $RestaurarMemoria = (Resolve-Path $RestaurarMemoria).Path }

if ($ExportarMemoria) {
    Export-Memoria
    exit 0
}

# --- execução ---
$instalarTudo = -not $Verificar -and -not $SoRegras
$exeAiMemory = $null

if ($instalarTudo -and -not $SemAiMemory) {
    Add-Linha 'ai-memory:'
    $exeAiMemory = Install-AiMemory
}

$hashFonte = Get-HashOuNulo $fonte
Add-Linha "Regras globais (fonte $($hashFonte.Substring(0, 12))):"
Sync-Regras $hashFonte
if ($null -ne $exeAiMemory) { Sync-RegrasAiMemory $exeAiMemory }

if ($instalarTudo) {
    Add-Linha 'Skills:'
    Install-Skills
}

if ($instalarTudo) {
    Add-Linha 'Reinicie os agentes abertos para carregarem hooks, MCP, regras e skills.'
}

Write-Host $relatorio.ToString()

if ($Verificar -and $relatorio.ToString() -match 'DIVERGE|ausente') { exit 1 }
