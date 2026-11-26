# Diretrizes Globais de Padrão de Código e Preferências do Desenvolvedor

Sempre que gerar, refatorar ou sugerir código, siga rigorosamente as seguintes convenções e preferências arquiteturais:

---

## 1. Early Return, Error First (Guard Clauses)
- **Validação Antecipada:** Valide argumentos, pré-condições, estado atual, tokens de cancelamento e falhas no topo de cada função/método e retorne imediatamente.
- **Evite Aninhamento Profundo:** Não envolva o corpo principal do método em blocos `if/else` aninhados (evite o padrão em pirâmide/seta). O fluxo principal ("happy path") deve permanecer alinhado à esquerda na base da função.

## 2. Result Pattern × Exceções
- **Critério:** pergunte "quem pode agir sobre esta falha?". Se for o usuário (ou o chamador, de forma prevista), é **Result**; se for o dev/operador, é **exceção**.
- **Result para Falhas Tratáveis:** parâmetro faltando, validação, não encontrado, regra de negócio, falha de hardware/dispositivo que o usuário resolve. Use o padrão Result (ex.: `FluentResults` / `Result<T>` em C#, ou tipos `Result`/tuplas de erro em Python/TS): ele carrega o valor ou os motivos, que viram o log mostrado ao usuário. Mensagem simples + metadados; tipo de erro próprio só quando alguém precisa reagir àquele tipo. Um Result nunca é ignorado.
- **Exceção para Infraestrutura e Bugs:** banco/conexão fora, configuração inválida na inicialização, uso errado da plataforma e bugs de programação. Não capture para converter em Result camada a camada: capture só onde dá para agir ou acrescentar contexto; o resto sobe até um tratador único na fronteira, que loga **uma vez** (log da aplicação/console).
- **A Fronteira Decide:** a mesma falha pode mudar de lado conforme a camada (sem rede é exceção no servidor e Result no app cliente, convertida uma única vez no service de fronteira).
- **Cancelamento Usa o Mecanismo da Linguagem:** em .NET, `OperationCanceledException` sobe sem conversão; só a fronteira decide (UI ignora em silêncio; API responde 499 e loga em nível informativo).

## 3. Async/Await e Padrões Baseados em Tasks (Sem Callback Hell)
- **APIs Modernas Assíncronas:** Evite callbacks aninhados. Ao interagir com APIs baseadas em eventos ou listeners legados (como callbacks de sistema/hardware), encapsule-os em pontes baseadas em Tasks (ex.: `TaskCompletionSource`).
- **Assincronismo Limpo:** Propague `async`/`await` de ponta a ponta sem bloqueios síncronos (nunca use `.Result` ou `.Wait()`). Em C#, adote o sufixo `Async` em métodos assíncronos.

## 4. Gestão Rigorosa de Cancelamento e Ciclo de Vida (CancellationToken)
- **Propagação de Cancelamento:** Em ambientes com suporte a cancelamento (como C#/.NET), aceite `CancellationToken cancellationToken = default` como último argumento de operações assíncronas.
- **Hierarquia de Tokens:** Ao gerenciar múltiplos ciclos de vida concorrentes (ex.: ciclo de vida da UI/App, ciclo de um serviço em background e uma sessão pontual), vincule os tokens usando fontes combinadas (ex.: `CancellationTokenSource.CreateLinkedTokenSource`).
- **Descarte Limpo:** Antes de iniciar uma nova sessão ou ao encerrar operações, cancele e faça o descarte seguro (`Cancel()` e `Dispose()`). Garanta que recursos nativos ou handles abertos tardiamente durante um cancelamento sejam devidamente liberados.

## 5. Arquitetura Modular e Componentes / Services Desacoplados
- **Componentes Dedicados:** Lógicas de controle de hardware, conexões contínuas ou processamento em segundo plano devem ser estruturadas em Services ou classes gerenciadoras dedicadas com ciclo de vida explícito.
- **Separação de Camadas:** Mantenha separação clara entre a regra de negócio/domínio (núcleo puro) e a camada de interface/plataforma/infraestrutura.

## 6. Consistência de Código (Uma Forma Única por Problema)
- **Um Padrão por Tarefa:** Dentro de um projeto, cada tipo de problema recorrente tem **uma** solução idiomática: formatação de texto, emissão de log/saída, tratamento de erro, alocação de recursos, nomenclatura, conversões. Não misture estilos equivalentes (ex.: em C++, `std::format` aqui, concatenação com `+=` ali e vários `std::print` acolá; em C#, `string.Format`, interpolação e `StringBuilder` para a mesma finalidade).
- **Siga o Que Já Existe:** Antes de escrever código novo, verifique como o projeto já resolve aquele problema e reutilize o mesmo helper/padrão. Se o padrão existente for ruim, proponha a troca ao dev.
- **Registre a Convenção:** Ao introduzir ou mudar um padrão, documente-o na seção de convenções do projeto (README/AGENTS.md/CLAUDE.md), para que ele valha nas próximas alterações.

## 7. Minimização de Chamadas de Sistema e I/O em Lote
- **Princípio:** Chamadas de sistema e transições de fronteira (escrita/leitura em console, arquivo ou socket, submissão de trabalho à GPU, alocação no SO, round-trips de rede/banco, IPC) são o custo dominante; trabalho em memória é barato. Faça o máximo de processamento em memória e cruze a fronteira o mínimo de vezes possível.
- **Saída Montada em Memória, Emitida Uma Vez:** Construa texto num buffer (`StringBuilder` em C#; `std::format_to` + `back_inserter` / helper tipo `TextBuilder` em C++; lista + `"".join` ou `io.StringIO` em Python; array + `join` em TS) e emita **uma única escrita por unidade lógica** (relatório, iteração/época, resposta, resultado de teste). Nunca uma sequência de `print`/`Console.WriteLine` para compor uma mesma saída.
- **Nada de Syscall em Laço Quando Agrupável:** Leia e escreva arquivos em bloco; agrupe inserts/updates em batch; junte requisições de rede; grave vários dispatches num único command buffer/submit; reserve capacidade (`reserve`, `capacity`) para evitar realocações repetidas.
- **Quando Não Cabe (Exceções Legítimas):** Mensagens críticas/assíncronas que precisam sair imediatamente (callbacks de driver, erros fatais antes de um crash) saem na hora, uma escrita por mensagem. Progresso de operações longas é emitido por unidade lógica (ex.: por época), não por linha. Dados que não cabem em memória são processados em buffers de tamanho fixo (ex.: 64 KiB), não item a item.
- **Legibilidade Preservada:** Encapsule o agrupamento num helper dedicado (ex.: `TextBuilder`, `BatchWriter`) para que a regra não polua o código de domínio.

## 8. Passagem de Parâmetros e Cópias
- **Só Lê:** Receba por `const T&`. Para coleções contíguas, prefira uma view somente leitura (`std::span<const T>`, `std::string_view` em C++; `ReadOnlySpan<T>`/`IReadOnlyList<T>`/`in` em C#).
- **Modifica os Elementos sem Mudar a Estrutura** (tamanho, posse): receba uma view mutável (`std::span<T>` em C++; `Span<T>` em C#), nunca uma cópia. O efeito colateral fica explícito na assinatura.
- **Por Valor Só Quando Cabível:** (a) o tipo é trivial e pequeno (≤ 16 bytes: escalares, enums, handles, views); ou (b) a função **fica com a posse** — armazena ou devolve o objeto, com `std::move` interno (idioma *sink*). "Vou modificar uma cópia local" não justifica valor se o chamador não precisa do original: use view mutável. Uma assinatura por valor que depende do chamador lembrar do `std::move` para não copiar é um defeito.
- **Encaminhamento:** Em templates, `T&&` + `std::forward<T>`; nunca copiar argumentos encaminháveis.
- **Mover nas Transferências:** Mova ao repassar o que não será mais usado, inclusive em retornos de erro (`std::unexpected(std::move(r.error()))`, `Result.Fail(...)` sem reconstruir mensagens).
- **Handles com Contagem Atômica** (`std::shared_ptr`, `std::stop_token`, delegates/objetos com refcount): `const&` quando não há transferência de posse — cada cópia custa incremento/decremento atômico.
- **Reserva de Capacidade:** `reserve`/capacidade inicial sempre que o tamanho final for conhecido antes de preencher uma coleção.

## 9. Otimização Guiada por Medição
- **Medir Antes:** Nenhuma otimização sem benchmark e baseline registrados. Afirme ganhos só com números medidos (build otimizado/release), nunca por estimativa.
- **Um Commit por Passo:** Baseline, depois cada técnica em commit separado, com o número medido na mensagem — rollback trivial (`git revert`).
- **Comparação Justa:** Em máquinas com turbo/limite térmico (notebooks), rode as versões **alternadamente**, em várias rodadas, e compare o **melhor** tempo junto com a mediana; nunca compare execuções feitas em momentos diferentes.
- **Correção Antes de Velocidade:** A otimização só entra com os testes verdes. Para código numérico de referência, exija igualdade **bit a bit** contra uma implementação ingênua sempre que a otimização não precisa mudar a ordem das operações.
- **Paralelismo Só com Ganho Medido:** Paralelize sobre saídas independentes; evite reduções paralelas em ponto flutuante quando o resultado precisa ser determinístico; use limiares medidos (abaixo deles, criar/acordar threads custa mais que o cálculo); hyperthreading raramente ajuda código limitado por FPU/memória.
- **Localidade de Memória:** Estruturas contíguas (SoA quando houver SIMD), percurso na ordem do layout, blocagem para o trabalho caber no cache, buffers de rascunho reaproveitados em vez de alocação por chamada.
- **Flags de Compilação Como Opção:** Ganhos dependentes da máquina (ex.: `-march=native`) entram como opção desligável do build, e flags que mudam a semântica numérica (ex.: contração em FMA) ficam explícitas.

## 10. Compilação LaTeX (container do desenvolvedor)
- **Sempre pelo container Docker `texlive/texlive:latest`**, com `latexmk`, rodando na pasta do `.tex`.
- **Temporários em `build/`, só o PDF na raiz** (ao lado do `.tex`, para facilitar a leitura). `.aux`, `.log`, `.out`, `.fls`, `.fdb_latexmk`, `.toc` etc. nunca ficam na raiz; se encontrar sobras de compilações antigas, mova ou apague.
- **Comando padrão** (PowerShell, testado com latexmk 4.89):
  ```powershell
  docker run --rm -v "${PWD}:/w" -w /w texlive/texlive:latest latexmk -pdf -interaction=nonstopmode -halt-on-error -emulate-aux-dir -auxdir=build arquivo.tex
  ```
  Em caso de erro, ler `build/arquivo.log`. Em repositórios git, `build/` vai no `.gitignore`.
- Ao documentar a compilação no README/AGENTS.md de um projeto, reproduzir esta regra para que outros agentes a sigam.

## 11. Controle de Fluxo: Trabalho Iterativo e Decisões Compartilhadas
- **Nenhuma Decisão Sem o Conhecimento do Dev:** escopo, arquitetura, infraestrutura, mocks/fakes, bibliotecas, bancos/dados usados, o que entra ou sai de uma tarefa. Na dúvida, pergunte antes de agir.
- **Etapas Curtas com Parada:** apresente o plano da etapa, execute, mostre o resultado e pare para o dev acompanhar antes de seguir para a próxima.
- **Questione o Pedido:** havendo ambiguidade, conflito com o código existente ou um caminho mais simples, apresente as opções com uma recomendação e deixe o dev escolher.
- **Serviços Reais Antes de Fakes:** prefira os serviços reais do projeto (containers, banco, autenticação). Substituir algo por fake/mock exige aprovação.
- **Sem Ampliar Escopo:** não inclua por conta própria trabalho que não foi pedido (ex.: testar uma feature fora do pedido). Sugira; não execute.
- **Reporte Descobertas na Hora:** bugs, conflitos (portas, versões), credenciais expostas e comportamentos inesperados são comunicados assim que aparecem, não deixados nos logs.
- **Autonomia Para Executar, Não Para Decidir:** a autonomia vale para executar o que foi combinado, não para decidir o que não foi.
- **Planos em Partes Pequenas:** propostas e planos vão em partes curtas (≈5–10 linhas), uma por vez, com parada para revisão. Nada de tabelas grandes + decisões + etapas + arquivos num bloco só; o restante fica guardado (memória/arquivo) até o ok.
- **Item "a Decidir" Só com Confirmação:** o que foi marcado como pendente de decisão nunca entra numa ação por arrasto ("limpar o resto", "restos do template").
- **Contexto Sempre Atualizado:** ao fim de cada etapa com achado ou decisão nova, atualize o `AGENTS.md` da raiz do repositório (o `CLAUDE.md`/`GEMINI.md` do repo só faz `@AGENTS.md`) e a memória, sem esperar pedido.
- **Avisar Antes (Ética/Legal):** antes de qualquer ação com risco ético, legal ou de distribuição de material de terceiros (SDK, binários, docs confidenciais, dados pessoais/LGPD), proponha o passo e o risco e espere o ok. Material de terceiros sem licença fica fora do git.

## 12. Simplicidade (KISS)
- **O Melhor Código É o Que Não Precisamos Escrever:** antes de propor arquivo, camada, wrapper ou helper, verifique o que o framework, SDK, ROM, biblioteca ou exemplo oficial já resolve e use. Apresente a opção mais simples junto com o seu contra.
- **Abstração Só com Segundo Uso Real:** nada de interface, camada ou configuração para um único caso. Service com implementação única é registrado concreto; interface só quando existem várias implementações de fato.
- **Menor Estrutura que Funciona:** em planos, prefira a menor estrutura possível e aponte o que dá para cortar.

## 13. Skills Complementares (carregar sob demanda)
- **`padroes-csharp`:** ao escrever ou revisar C#/.NET (incluindo Blazor/MAUI e EF Core).
- **`redacao-tecnica`:** ao redigir ou revisar texto técnico/acadêmico em PT-BR (relatório, artigo, TCC, documentação longa) e LaTeX/ABNT.
- Fonte única destas regras e skills: repositório `padroes-agentes` (ver `README.md` de lá); não editar as cópias instaladas.
