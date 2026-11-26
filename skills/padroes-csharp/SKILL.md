---
name: padroes-csharp
description: Convenções de C#/.NET do desenvolvedor - tratamento de erros (Result × exceção, FluentResults, FluentValidation), async/cancelamento/concorrência com Tasks, uso do ecossistema Microsoft (Identity, IHttpClientFactory, IDbContextFactory, Options, ILogger, DI) e estilo. Use ao escrever, refatorar, revisar ou planejar código C#, ASP.NET Core, Blazor, MAUI ou EF Core.
---

# Padrões C# / .NET

Valem junto com as regras globais (guard clauses, Result × exceção, async, cancelamento, KISS). O `AGENTS.md` do projeto prevalece quando for mais específico.

## 1. Erros: Result × exceção

**Critério:** "quem pode agir sobre esta falha?" Usuário/chamador → `Result`. Dev/operador → exceção.

### Bibliotecas
- **FluentResults:** `Result`/`Result<T>` para operações que podem falhar de forma prevista. O valor ou os motivos (erros, sucessos, metadados) viajam juntos e viram o log mostrado ao usuário.
- **FluentValidation:** validadores `AbstractValidator<T>`, executados no começo do caso de uso (como guard clauses). Os erros do `ValidationResult` viram `Result.Fail` com o nome do campo nos metadados. Nunca `ValidateAndThrow`.

### Result
- Para: parâmetro faltando, validação, não encontrado, regra de negócio, falha de dispositivo que o usuário resolve.
- Padrão: `Result.Fail("mensagem")`, com `.WithMetadata("Campo", valor)` quando ajudar a depurar. **Não** criar hierarquia de classes de erro: um tipo próprio (`: Error`) só existe quando alguém reage àquele tipo (ex.: não encontrado → 404).
- Um `Result` nunca é descartado: quem recebe trata `IsFailed` ou repassa. Encadear com `Bind`/`Map`.

### Exceção
- Para: banco/conexão fora, configuração inválida na inicialização, uso errado da plataforma (ex.: duas operações simultâneas no mesmo `DbContext` é bug, corrigido com factory, nunca capturado), bugs de programação.
- Capture só onde dá para agir ou acrescentar contexto. O resto sobe até o tratador único da fronteira, que loga **uma vez**:
  - ASP.NET Core: `IExceptionHandler` + `ProblemDetails`;
  - Blazor: `ErrorBoundary`.
- A mesma falha pode mudar de lado conforme a camada: sem rede é exceção no servidor; no app cliente (MAUI) o service de fronteira converte, uma única vez, em `Result` ("verifique a conexão").

### Cancelamento
- `OperationCanceledException` sobe sem conversão (EF, `HttpClient` e streams já cancelam assim).
- Só a fronteira decide: UI ignora em silêncio (o usuário saiu); API responde 499 e loga em `Information`.

## 2. Async, cancelamento e concorrência

### O token é uma corrente que vem de cima
- Nasce em quem sabe que a operação perdeu sentido:
  - componente/página: token cancelado no `Dispose` (o usuário saiu da página);
  - action ASP.NET: o parâmetro `CancellationToken` já é o `RequestAborted`;
  - `BackgroundService`: o `stoppingToken`;
  - aplicação: `IHostApplicationLifetime.ApplicationStopping`.
- Desce até o I/O: service → repositório → `ToListAsync(ct)`, `HttpClient`, streams, `Task.Delay(ct)`, `WaitAsync(ct)`. Ex.: o usuário pediu uma consulta pesada e saiu da página → o token mata a consulta no banco.
- `= default` na assinatura é para quem chama de fora; dentro da corrente o token é **sempre** repassado.
- Vários ciclos de vida: `CancellationTokenSource.CreateLinkedTokenSource(tokenUi, tokenApp)`. Timeout com `CancelAfter`. Quem cria o CTS faz `Dispose`.
- Passos que **não podem** parar no meio (limpeza no `finally`, compensação, auditoria após a ação já feita) usam `CancellationToken.None` de propósito, com comentário.
- Laço pesado de CPU: `ct.ThrowIfCancellationRequested()` a cada lote.

### Concorrência com Tasks, sem threads na mão
| Em vez de | Use |
|---|---|
| `Thread.Sleep` | `await Task.Delay(tempo, ct)` |
| `lock` em código async | `SemaphoreSlim(1, 1)` + `await WaitAsync(ct)`, `Release()` no `finally` |
| `.Result`, `.Wait()`, `GetAwaiter().GetResult()` | `await` |
| `Thread` próprio, fila + polling | `Channel<T>` (produtor/consumidor) |
| `System.Timers` / `Timer` com callback | `PeriodicTimer` + `await WaitForNextTickAsync(ct)` |
| `Parallel.ForEach` com I/O | `Parallel.ForEachAsync` com `MaxDegreeOfParallelism` |
| Evento/callback legado | `TaskCompletionSource` com `RunContinuationsAsynchronously` |

- Operações independentes: `Task.WhenAll`, todas com o mesmo token; muitas → limitar com `ForEachAsync` ou semáforo.
- Nada de "dispara e esquece": `async void` só em handler de evento; trabalho em segundo plano vai para `BackgroundService` alimentado por `Channel<T>`.
- `Task.Run` só para tirar CPU pesada da thread de UI; no servidor ASP.NET não.
- Estado compartilhado: primeiro evitar (imutável, cópia por operação); depois `Interlocked`/`ConcurrentDictionary`; semáforo por último.
- Sem `ConfigureAwait(false)` em código de aplicação. `ValueTask` só com ganho medido.

## 3. Ecossistema Microsoft: usar o que já existe

Antes de escrever infraestrutura, procurar em `Microsoft.Extensions.*`, ASP.NET Core e EF Core. Fazer à mão só com motivo registrado no `AGENTS.md`.

### Autenticação e autorização
- **ASP.NET Core Identity**, nunca login próprio: hash de senha, bloqueio, 2FA, recuperação de senha, confirmação de e-mail e login externo já vêm prontos.
- Sessão conforme o cliente: cookie (Blazor Server/MVC); `MapIdentityApi` ou JWT (SPA/mobile); provedor externo (Entra ID via `Microsoft.Identity.Web`) em ambiente corporativo.
- Autorização por policy (`AddAuthorization` + `[Authorize(Policy = ...)]`), não `if (role == ...)` espalhado. Blazor: `AuthenticationStateProvider` + `AuthorizeView`.

### HttpClient
- Nunca `new HttpClient()` por chamada (esgota sockets) nem estático eterno (ignora DNS).
- `IHttpClientFactory` com cliente tipado: `AddHttpClient<MeuClient>(c => { c.BaseAddress = ...; c.Timeout = ...; })`, valores da configuração.
- Resiliência com `Microsoft.Extensions.Http.Resilience` (`AddStandardResilienceHandler`), sem laço de retry próprio.
- O que se repete em toda chamada (autenticação, correlação, log): `DelegatingHandler`.

### DbContext
| Cenário | Forma |
|---|---|
| API/MVC (um escopo por request) | `DbContext` scoped injetado |
| Blazor Server (circuito longo), MAUI/desktop, `BackgroundService`, singletons | `IDbContextFactory`, um contexto por operação (`await using`) |
| Operações paralelas no banco (`WhenAll`) | Um contexto da factory por task |

- `DbContext` não é thread-safe: duas operações simultâneas no mesmo contexto é bug.
- Leitura com `AsNoTracking` e projeção em `Select` direto para o DTO; evitar N+1.
- `SaveChanges` já é transacional; transação explícita só com vários `SaveChanges`: `await using var transacao = await context.Database.BeginTransactionAsync(ct)` + `CommitAsync` no fim. O rollback acontece pelo dispose; não chamar `RollbackAsync` no `catch` (com o token cancelado ele lança de novo).
- Esquema por migrations; nunca `EnsureCreated` em produção.

### Demais peças
- **Configuração:** Options (`IOptions`/`IOptionsSnapshot`/`IOptionsMonitor`) com `ValidateOnStart`: configuração inválida derruba a aplicação na inicialização. Segredos em `user-secrets` (dev) e variável de ambiente/cofre (produção), nunca no git.
- **Log:** `ILogger<T>` estruturado, com template (`"Pedido {Id}"`), não interpolação. Caminho quente: `[LoggerMessage]`.
- **DI:** respeitar tempos de vida; nunca injetar scoped em singleton; validação de escopos ligada no dev. Várias implementações: keyed services.
- **Prontos:** cache `HybridCache`/`IMemoryCache`; tempo `TimeProvider` (não `DateTime.Now`); `AddHealthChecks`; `AddRateLimiter`; JSON `System.Text.Json`.

## 4. Estilo e organização

### Tipos
- Sem `record`, sem `sealed`, sem `#region`. Classes comuns com construtor primário e propriedades get-only:
  `public class Item(string nome) { public string Nome { get; } = nome; }`.
- Interface só com mais de uma implementação real; service único registrado concreto (inclusive `AddHttpClient<MeuClient>()`).
- Construtor não carrega dados; carregamento sob demanda.
- Nullable ligado (`<Nullable>enable</Nullable>`); aviso de nulo é corrigido, não silenciado com `!`.
- `DateTimeOffset` para instantes gravados; `decimal` para dinheiro.

### Uma forma só por construção
- Namespace de escopo de arquivo; `is null` / `is not null`; coleção vazia `[]`; `switch` de expressão para mapear valores; interpolação como forma única de formatar texto.
- Nomes: PascalCase, `_campoPrivado`, sufixo `Async`, prefixo `I` em interface. O idioma dos nomes é definido no `AGENTS.md` do projeto.

### LINQ
- `IQueryable` do EF materializa com `ToListAsync(ct)` (`FirstOrDefaultAsync(ct)`, `AnyAsync(ct)`...), nunca `ToList()` síncrono sobre consulta ao banco.
- `ToList()` só sobre coleção já em memória. Materializar uma vez; não enumerar duas vezes a mesma consulta.

### Arquivos
- Uma classe por arquivo, sem tipos aninhados. Métodos de extensão em `Extensions/`.

### Ferramentas
- `.editorconfig` com estas regras + `dotnet format` + analisadores do .NET (`<AnalysisLevel>latest</AnalysisLevel>`): o estilo é cobrado pela ferramenta, não pelo agente.
