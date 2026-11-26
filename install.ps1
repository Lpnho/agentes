#Requires -Version 7
<#
.SYNOPSIS
    Instala as regras globais e as skills deste repositório em todos os agentes.
.DESCRIPTION
    1. Copia regras/GLOBAL.md para o arquivo de instruções global de cada agente
       (backup .bak-<data> do arquivo anterior quando ele difere).
    2. Instala as skills de skills/ via `npx skills add` (fonte em ~/.agents/skills,
       links para cada agente).
    3. Instala as skills de terceiros listadas em skills-terceiros.txt que ainda
       não estão em ~/.agents/skills.
    Roda em Windows, Linux e macOS (PowerShell 7+). Idempotente.
.EXAMPLE
    ./install.ps1              # instala tudo
    ./install.ps1 -Verificar   # só confere se as cópias batem com regras/GLOBAL.md
    ./install.ps1 -SoRegras    # só as regras globais, sem skills
#>
[CmdletBinding()]
param(
    [switch]$Verificar,
    [switch]$SoRegras
)

$ErrorActionPreference = 'Stop'

$fonte = Join-Path $PSScriptRoot 'regras/GLOBAL.md'
$listaTerceiros = Join-Path $PSScriptRoot 'skills-terceiros.txt'
$agentes = @('claude-code', 'antigravity-cli', 'gemini-cli', 'codex', 'opencode', 'github-copilot')
$destinos = @(
    '.claude/CLAUDE.md'
    '.gemini/GEMINI.md'
    '.codex/AGENTS.md'
    '.config/opencode/AGENTS.md'
    '.copilot/copilot-instructions.md'
) | ForEach-Object { Join-Path $HOME $_ }

$relatorio = [System.Text.StringBuilder]::new()

function Get-HashOuNulo([string]$caminho) {
    if (-not (Test-Path $caminho)) { return $null }
    return (Get-FileHash $caminho -Algorithm SHA256).Hash
}

function Sync-Regras([string]$hashFonte) {
    $carimbo = Get-Date -Format 'yyyyMMdd-HHmmss'
    foreach ($destino in $destinos) {
        $hashDestino = Get-HashOuNulo $destino
        if ($hashDestino -eq $hashFonte) {
            [void]$relatorio.AppendLine("  ok        $destino")
            continue
        }
        if ($Verificar) {
            $estado = if ($null -eq $hashDestino) { 'ausente' } else { 'DIVERGE' }
            [void]$relatorio.AppendLine("  $($estado.PadRight(9)) $destino")
            continue
        }
        if ($null -ne $hashDestino) {
            Copy-Item $destino "$destino.bak-$carimbo"
        }
        New-Item -ItemType Directory -Force (Split-Path $destino) | Out-Null
        Copy-Item $fonte $destino -Force
        [void]$relatorio.AppendLine("  copiado   $destino")
    }
}

function Invoke-SkillsAdd([string]$origem, [string[]]$skills) {
    $saida = & npx -y skills@latest add $origem -g -s @skills -a @agentes -y 2>&1
    if ($LASTEXITCODE -eq 0) {
        [void]$relatorio.AppendLine("  ok        $origem ($($skills -join ', '))")
        return
    }
    [void]$relatorio.AppendLine("  FALHOU    $origem ($($skills -join ', '))")
    [void]$relatorio.AppendLine(($saida | Select-Object -Last 8 | Out-String))
}

function Install-Skills {
    if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
        [void]$relatorio.AppendLine('  npx não encontrado: instale o Node.js (https://nodejs.org) e rode de novo.')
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
            [void]$relatorio.AppendLine("  já existe $origem ($($skills -join ', '))")
            continue
        }
        Invoke-SkillsAdd $origem $faltando
    }
}

if (-not (Test-Path $fonte)) {
    throw "Fonte não encontrada: $fonte"
}

$hashFonte = Get-HashOuNulo $fonte
[void]$relatorio.AppendLine("Regras globais (fonte $($hashFonte.Substring(0, 12))):")
Sync-Regras $hashFonte

if (-not $Verificar -and -not $SoRegras) {
    [void]$relatorio.AppendLine('Skills:')
    Install-Skills
}

if (-not $Verificar) {
    [void]$relatorio.AppendLine('Pendente manual: atualizar a página global profile/preferencias_codigo.md do ai-memory (ver README).')
}

Write-Host $relatorio.ToString()

if ($Verificar -and $relatorio.ToString() -match 'DIVERGE|ausente') { exit 1 }
