# padroes-agentes

Fonte única das minhas regras de código, de fluxo de trabalho e de redação para agentes de IA (Claude Code, Antigravity/Gemini, Codex, OpenCode, Copilot).

## O que tem aqui

| Caminho | Papel | Quando vale |
|---|---|---|
| `regras/GLOBAL.md` | Regras globais §1–§13 (código, LaTeX, fluxo, KISS) | Sempre: copiado para o arquivo de instruções global de cada agente |
| `skills/padroes-csharp/` | Convenções C#/.NET e EF Core | Sob demanda, ao mexer com C# |
| `skills/redacao-tecnica/` | Redação técnica PT-BR e LaTeX/ABNT | Sob demanda, ao escrever relatório/artigo |
| `skills-terceiros.txt` | Skills de terceiros que eu uso (humanizer, grilling, find-skills) | Reinstaladas pelo instalador |
| `install.ps1` | Instalador/verificador | — |

### Por que esse formato (e não MCP ou subagente)
- **Regras de código e fluxo → arquivo de instruções global.** Precisam valer em toda sessão; skill só carrega quando o agente decide, então regra obrigatória não pode depender disso.
- **C# e redação → skills.** Só importam em parte das sessões; como skill, não ocupam contexto quando não são usadas. O §13 do `GLOBAL.md` aponta para elas, para o agente lembrar de carregar.
- **MCP não se aplica:** MCP serve para ferramentas e dados dinâmicos. Regras são texto estático. A memória dinâmica já é o ai-memory.
- **Subagente revisor (opcional, não feito):** dá para criar um agente que revisa um diff contra estas regras. Fica como ideia.

## Instalar numa máquina nova

Pré-requisitos: PowerShell 7+ (`winget install Microsoft.PowerShell`), Node.js (para `npx`), git e os agentes que você usa já instalados.

**Na máquina antiga** (opcional, para levar as memórias):
```powershell
./install.ps1 -ExportarMemoria ./memoria.tar.gz
```
O arquivo tem memórias pessoais: leve por pendrive/nuvem privada, **nunca pelo git** (o `.gitignore` já bloqueia `*.tar.gz`).

**Na máquina nova:**
```powershell
git clone <url-deste-repo> padroes-agentes
cd padroes-agentes
./install.ps1                                      # sem memórias antigas
./install.ps1 -RestaurarMemoria ./memoria.tar.gz   # com memórias antigas
```

O instalador:
1. **ai-memory:** se não existir, baixa e instala pelo instalador oficial (`akitaonrails/ai-memory`, confere SHA-256); restaura o backup, se informado; roda `ai-memory setup` (servidor no logon + MCP, hooks e skills) **só** para Claude Code, Antigravity, Codex, OpenCode e Copilot. A lista é explícita porque a detecção automática pega pastas criadas pelo `npx skills` para agentes que não uso.
2. **Regras:** copia `regras/GLOBAL.md` para os arquivos abaixo (com backup `.bak-<data>` do anterior, se diferente) e espelha o conteúdo na página global `profile/preferencias_codigo.md` do ai-memory:
   - `~/.claude/CLAUDE.md`
   - `~/.gemini/GEMINI.md`
   - `~/.codex/AGENTS.md`
   - `~/.config/opencode/AGENTS.md`
   - `~/.copilot/copilot-instructions.md`
3. **Skills próprias:** instala `skills/` com `npx skills add` (cópia em `~/.agents/skills` e links para Claude Code, Antigravity, Gemini CLI, Codex, OpenCode e Copilot).
4. **Skills de terceiros:** instala as de `skills-terceiros.txt` que ainda não existem.

Opções: `-Verificar` (só confere as cópias; sai com 1 se divergir), `-SoRegras`, `-SemAiMemory`.

O que **não** vai junto: memórias locais do Claude Code (`~/.claude/projects/*/memory`) e o contexto de cada projeto (fica no `AGENTS.md` de cada repositório).

## Mudar uma regra (convenção)

1. Edite **só** aqui (`regras/GLOBAL.md` ou `skills/*/SKILL.md`). Nunca edite as cópias instaladas: elas são sobrescritas.
2. Rode `./install.ps1` (atualiza as cópias e a página do ai-memory) e depois `./install.ps1 -Verificar`.
3. Faça commit.

Regra nova que vale para qualquer linguagem vai no `GLOBAL.md`. Regra de uma linguagem ou de um tipo de tarefa vira skill. Decisão de um projeto vai no `AGENTS.md` do projeto, não aqui.
