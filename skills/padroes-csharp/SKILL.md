---
name: padroes-csharp
description: Convenções de C#/.NET do desenvolvedor (estilo de tipos, async, organização de arquivos, EF Core, uso do framework antes de código próprio). Use ao escrever, refatorar ou revisar código C#, Blazor, MAUI ou ASP.NET Core. Complementa as regras globais (guard clauses, Result pattern, async/cancelamento, KISS).
---

# Padrões C# / .NET

Valem junto com as regras globais (§1–§12). O `AGENTS.md` do projeto prevalece quando for mais específico.

## Tipos e estilo
- **Sem `record` e sem `sealed`.** Use classes comuns, de preferência com construtor primário e propriedades get-only:
  `public class Item(string nome) { public string Nome { get; } = nome; }`. Vale para modelos, erros do `Result` e auxiliares.
- **Sem `#region`/`#endregion`.**
- **Interface só com mais de uma implementação real.** Service único é registrado concreto no DI, inclusive cliente HTTP tipado (`AddHttpClient<MeuClient>()`).

## Async
- Async de ponta a ponta, sufixo `Async`, `CancellationToken cancellationToken = default` como último parâmetro (regras globais §3–§4).
- **Sem `ConfigureAwait(false)`.**
- **Requisições independentes:** dispare as tasks e aguarde com `Task.WhenAll`, todas recebendo o token do chamador.
- Construtor não carrega dados; carregamento sob demanda.

## Organização de arquivos
- **Uma classe por arquivo.** Sem tipos aninhados: modelos de formulário vão para `Models/`, structs auxiliares para arquivo próprio.
- **Métodos de extensão** (`static class XExtensions`) em `Extensions/` (namespace `<Projeto>.Extensions`).

## Framework antes de código próprio (KISS aplicado ao .NET)
Antes de escrever infraestrutura, verifique o recurso pronto, por exemplo:
- configuração: `Microsoft.Extensions.Configuration` + `IOptionsMonitor<T>` (`reloadOnChange`), sem leitor/gravador próprio;
- HTTP: `BaseAddress`/`Timeout` no `AddHttpClient`, sem CTS e montagem de URL próprios;
- sessão/autorização: `AuthenticationStateProvider` + `[Authorize]`/`AuthorizeRouteView`;
- ordenação natural: `CompareOptions.NumericOrdering` (.NET 10), sem regex.
Apresente o contra da opção (ex.: Options lança exceção na validação → valide num ponto só, convertendo em `Result`).

## EF Core
- **Blazor Server / circuitos longos:** use `IDbContextFactory<TContext>` por operação
  (`await using var context = await factory.CreateDbContextAsync(cancellationToken);`). Não misture o contexto scoped e o factory na mesma operação.
- **Transação multi-tabela:** `await using var transaction = await context.Database.BeginTransactionAsync(cancellationToken);` dentro do `try`, `CommitAsync` no fim. **Rollback pelo dispose**: sem commit, a transação é desfeita ao sair do escopo (inclusive em `return Result.Fail(...)`). Não chame `RollbackAsync` no `catch` (com o token cancelado ele lança de dentro do `catch`).
- Leitura com `AsNoTracking()`; evite N+1 (`ToDictionaryAsync` por chaves, consultas em lote).
