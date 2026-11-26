---
name: redacao-tecnica
description: Padrão de redação técnica e acadêmica em PT-BR (relatório, artigo, TCC, documentação longa) e convenções LaTeX/ABNT. Use ao escrever, reescrever ou revisar esse tipo de texto ou trechos LaTeX, inclusive quando pedirem para "melhorar", "revisar" ou "deixar mais formal" um parágrafo.
---

# Redação técnica (PT-BR)

## Verbos e força das afirmações
- **Proibido:** "demonstrar", "provar" e "comprovar". Não há prova matemática.
- **"Confirmar" e "garantir":** só para o que é verdade por construção (código, definição, montagem).
- **Escala:** "mostrar" para o que os dados exibem > "indicar"/"sugerir" para interpretações > "uma possibilidade, que será investigada em trabalho futuro" para explicações não testadas.
- **Não generalize** além das unidades, condições e configurações testadas. Só generalize o que já é consenso.
- **Evite sem evidência:** "estatisticamente indistinguível" ou "significativo" sem teste estatístico; "generaliza pior"; "dominado por" (quando o certo é "mesma ordem de grandeza"); "testes preliminares" não registrados.
- **Estatística:** não introduza testes de hipótese nem valores de p sem pedido explícito. Prefira comparações descritivas: média ± desvio-padrão, contagens, em quantos casos um método supera o outro.

## Fontes e tom
- **Afirmação atribuída a um autor** é conferida no original (PDF) antes de entrar no texto. Nunca atribua de memória.
- **Literatura como oportunidade:** o que falta na área é apresentado como oportunidade ("abre caminhos", "torna atrativa a oportunidade de", "convida a explorar"), nunca como "lacuna", "brecha", "falha", "permanece pouco explorado" ou "apenas". Reconheça o mérito dos trabalhos citados antes de propor o próximo passo.
- **Estilo:** texto direto, frases curtas, sem floreio nem linguagem de venda. Para tirar marcas de texto de IA, use a skill `humanizer` se instalada.
- **Material para equipe:** regras e textos derivados de material pessoal entram sem citar de quem veio a regra (professor, orientador, trabalho de origem).

## LaTeX / ABNT
- **Compilação:** seguir a regra global (container `texlive/texlive:latest`, temporários em `build/`, só o PDF na raiz).
- **Figuras e tabelas:** identificação ("Figura 1 – Título") **acima**; só a fonte (`\fonte{...}`) **abaixo**; ambas em `footnotesize`, com travessão.
- **Tabelas:** `booktabs`, sem linhas verticais, corpo em `\footnotesize`. Não use `\resizebox`: tabela larga usa `tabularx` com colunas que quebram linha.
- **Números de resultados** vêm de script (`\input{Tabelas/tab_*.tex}`, CSV). Nunca digitados à mão.
- **Equações** sempre numeradas. Funções por partes com `cases`, não com a indicadora `\mathbb{1}`.
- **Decimal com vírgula:** `0{,}5` (pacote `icomma`).
- **Citações** numéricas `[1]` (`biblatex-abnt` + `biber`), na ordem em que aparecem. Sem notas de rodapé numeradas junto; use `*` ou `†`.
- **Siglas** por extenso no primeiro uso e na lista de siglas.
- **Pendências:** `% TODO` ou `\textit{[Placeholder: ...]}`; referência não conferida leva `% VERIFICAR` no `.bib`.

## Fluxo
- Por padrão, devolva o trecho LaTeX/texto no chat; o autor edita e compila. Edite o arquivo e compile só quando pedirem.
- Faça backup antes de sobrescrever um `.tex` com uma versão nova.
- No git entram só fontes (`.tex`, `.bib`, figuras); `build/` e PDFs ficam fora.
