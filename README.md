# Retail Analytics com MySQL

Data Analytics Challenge de **Banco de Dados II** (ADS, Faculdade de Tecnologia Senac). Uma rede de seis lojas na região metropolitana de Curitiba tem a base de vendas, mas não tem indicadores. Este projeto audita a base, grava as regras de negócio numa VIEW, calcula cinco KPIs em SQL e entrega um painel executivo com a recomendação para a diretoria.

Os demais exercícios da disciplina estão em [SQL-Class](https://github.com/PeSzpak/SQL-Class).

![Painel executivo](docs/dashboard.png)

**Relatório para entrega:** [`docs/Relatorio_Retail_Analytics.pdf`](docs/Relatorio_Retail_Analytics.pdf) (versão editável em `.docx` na mesma pasta), com as cinco questões respondidas.

**Para apresentar e estudar:** abra `docs/guia_de_apresentacao.html`. Ele traz a cola dos 5 números, o pitch de 3 minutos com as falas, o SQL de cada KPI explicado linha a linha e as perguntas prováveis da banca com resposta.

## Resumo em cinco números

| KPI | Resultado | O que significa |
|---|---|---|
| Receita líquida | **R$ 51.248,65** | Faturamento real das 323 vendas concluídas, de jan a out/2026 |
| Ticket médio | **R$ 158,66** | Caiu para R$ 112,91 em setembro e outubro |
| Margem bruta estimada | **38,96%** | O teto do catálogo é 42%. A diferença é o desconto |
| Taxa de perda | **10,28%** | Boqueirão e Estação perdem o dobro das outras lojas |
| Desconto concedido | **R$ 2.689,35** | Dado em 53,9% das vendas, sem aumentar a quantidade vendida |

**Recomendação principal.** Limitar o desconto a 5% e liberá-lo só para clientes Premium. Com o mesmo volume, a margem do período sobe R$ 1.367,35 e passa de 38,96% para 40,54%.

## Como rodar

Pré-requisito: MySQL 8.0 ou superior.

```bash
mysql -u root -p < sql/01_base_retail_analytics.sql   # base fornecida (cria o banco retail_analytics)
mysql -u root -p < sql/02_tratamento_dos_dados.sql    # auditoria + VIEW vw_vendas_tratadas
mysql -u root -p < sql/03_kpis.sql                    # os 5 KPIs com detalhamentos
```

O painel é um HTML estático. Basta abrir `dashboard/index.html` no navegador, sem servidor. Ele lê `dashboard/dados.js`, que é gerado pelo banco:

```bash
MYSQL="mysql -u root -p" ./scripts/gerar_dashboard.sh
```

O script recria a base, aplica o tratamento, roda `sql/04_dados_dashboard.sql` e grava o JSON. Nenhum número do painel foi digitado à mão. Se a base mudar, rode o script de novo e o painel acompanha.

## Estrutura

```
retail-analytics-mysql/
├── sql/
│   ├── 01_base_retail_analytics.sql   base fornecida pelo professor (sem alteração)
│   ├── 02_tratamento_dos_dados.sql    auditoria, regras de negócio, VIEW e conciliação
│   ├── 03_kpis.sql                    Questões 1 e 2: os 5 KPIs com resultado comentado
│   └── 04_dados_dashboard.sql         exporta os KPIs em JSON para o painel
├── scripts/gerar_dashboard.sh         roda 01 → 02 → 04 e grava dashboard/dados.js
├── dashboard/
│   ├── index.html                     Questão 3: painel executivo
│   └── dados.js                       dados gerados pelo banco
└── docs/
    ├── Relatorio_Retail_Analytics.docx  relatório da entrega (editável)
    ├── Relatorio_Retail_Analytics.pdf   relatório da entrega
    ├── guia_de_apresentacao.html      pitch, KPIs explicados e perguntas da banca
    ├── modelo_retail_analytics.png    diagrama da base
    └── dashboard.png                  captura do painel
```

## O enunciado e onde cada questão é respondida

| Questão | Pede | Onde está |
|---|---|---|
| 1. Definição dos indicadores (1,0) | 5 KPIs com finalidade clara | [Os cinco KPIs](#questão-1-os-cinco-kpis) e cabeçalho de `03_kpis.sql` |
| 2. Desenvolvimento SQL (2,5) | 5 consultas executáveis, legíveis e identificadas | `sql/03_kpis.sql`, explicado em [As consultas SQL](#questão-2-as-consultas-sql) |
| 3. Dashboard (1,0) | Título, contexto, 5 KPIs, gráficos, organização | `dashboard/index.html`, explicado em [O dashboard](#questão-3-o-dashboard) |
| 4. Interpretação (1,0) | Resultados e pelo menos uma recomendação fundamentada | [Interpretação e recomendações](#questão-4-interpretação-e-recomendações) |
| 5. Pitch (0,5) | Até 3 minutos para a diretoria | [Roteiro do pitch](#questão-5-roteiro-do-pitch-3-minutos) |

## A base

![Modelo da base](docs/modelo_retail_analytics.png)

Modelo estrela com uma tabela fato e três dimensões.

| Tabela | Tipo | Linhas | Conteúdo |
|---|---|---|---|
| `vendas` | fato | 360 | data, loja, produto, cliente, quantidade, preço, desconto e status |
| `lojas` | dimensão | 6 | nome e cidade (Curitiba, São José dos Pinhais, Colombo, Araucária) |
| `produtos` | dimensão | 12 | categoria, custo unitário e preço de catálogo |
| `clientes` | dimensão | 60 | cidade e segmento (Premium, Regular, Novo) |

Cada venda tem uma única linha de produto, então `vendas` já está no grão "item vendido". Não existe tabela de itens separada, como havia na TechVendas.

## Tratamento dos dados

O tratamento está em `sql/02_tratamento_dos_dados.sql` e tem três partes.

### Parte A. Auditoria

Antes de confiar em um número, a base passou por dez checagens.

| # | Checagem | Técnica | Resultado |
|---|---|---|---|
| A1 | Volume por tabela | `COUNT` + `UNION ALL` | 6 / 12 / 60 / 360 |
| A2 | Domínio do status | `GROUP BY status` | Concluída 323, Cancelada 22, Devolvida 15 |
| A3 | Período coberto | `MIN`, `MAX`, `DATE_FORMAT` | 01/01/2026 a 31/10/2026, 10 meses |
| A4 | Faixas válidas | `WHERE ... NOT BETWEEN` | 0 linhas inválidas |
| A5 | Política de desconto | `GROUP BY desconto_percentual` | só 0%, 5%, 10% e 15% |
| A6 | Preço praticado x catálogo | `INNER JOIN produtos` | 0 divergências |
| A7 | Integridade (órfãos) | `LEFT JOIN ... IS NULL` | 0 vendas sem loja, produto ou cliente |
| A8 | Cadastros sem movimento | `NOT EXISTS` | todo cliente comprou e todo produto vendeu |
| A9 | Duplicidade | `GROUP BY ... HAVING COUNT(*) > 1` | 0 lançamentos repetidos |
| A10 | Margem de catálogo | cálculo por produto | **42% em todos os 12 produtos** |

A base está íntegra. O trabalho de tratamento, então, não é limpar. É decidir as **regras de negócio**. A checagem A10 também virou a principal pista da análise. Se todo produto tem a mesma margem de catálogo, a margem real só pode cair por causa do desconto.

### Parte B. Regras de negócio na VIEW `vw_vendas_tratadas`

| Regra | Definição | Por quê |
|---|---|---|
| R1 | `receita_bruta = quantidade × preco_unitario` | valor de tabela da venda |
| R2 | `valor_desconto = receita_bruta × desconto_percentual / 100` | o desconto está em %, não em R$ |
| R3 | `receita_liquida = receita_bruta − valor_desconto` | o que o cliente pagou de fato |
| R4 | `custo_total = quantidade × custo_unitario` | custo vem do cadastro de produtos |
| R5 | `margem_bruta = receita_liquida − custo_total` | "estimada", pois não há frete, imposto nem comissão |
| R6 | Só `status = 'Concluída'` é receita | cancelada e devolvida não geraram caixa |
| R7 | `mes_referencia = DATE_FORMAT(data_venda, '%Y-%m')` | agrupa a série mensal |

A regra R6 tem um detalhe. As vendas canceladas e devolvidas **ficam** na VIEW, marcadas com `venda_concluida = 0`. Elas alimentam o KPI de perda. Apagá-las esconderia o problema.

A VIEW faz os três `INNER JOIN` uma vez só. Os KPIs leem dela e não repetem fórmula. Se a diretoria mudar a definição de receita, muda-se a VIEW e os cinco KPIs acompanham. É o mesmo raciocínio da camada de views da TechMarket, aplicado como camada "Silver" de uma arquitetura medalhão.

### Parte C. Conciliação

A VIEW não pode perder nem inventar linhas. A conciliação compara a tabela original com a VIEW: 360 linhas nas duas, 323 vendas concluídas e R$ 53.938,00 de receita bruta nas duas.

## Questão 1. Os cinco KPIs

O próprio quadro da base sugere os temas: receita, quantidade vendida, descontos, margem estimada e status das vendas. Cada KPI escolhido responde a uma pergunta que leva a uma decisão.

| # | KPI | Fórmula | Pergunta de negócio | Decisão que apoia |
|---|---|---|---|---|
| 1 | Receita líquida | Σ receita_liquida das vendas concluídas | Quanto a rede faturou de fato, e a tendência é de alta ou de queda? | metas mensais, sazonalidade |
| 2 | Ticket médio | receita líquida ÷ vendas concluídas | Quanto vale cada venda, e quais lojas vendem melhor e não só mais? | treinamento, venda casada |
| 3 | Margem bruta estimada | (receita líquida − custo) ÷ receita líquida | De cada R$ 100 vendidos, quanto sobra depois do custo do produto? | política de preço e desconto |
| 4 | Taxa de perda | (canceladas + devolvidas) ÷ total de vendas | Quanto do que foi vendido não virou receita, e onde? | processo de venda por loja |
| 5 | Impacto do desconto | desconto ÷ receita bruta, e margem e itens por faixa | O desconto compra volume ou só entrega margem? | teto e público do desconto |

A quantidade vendida aparece dentro dos KPIs 1, 2 e 5 (512 itens no total, itens por venda por loja e por faixa de desconto). Sozinha ela não leva a nenhuma decisão.

## Questão 2. As consultas SQL

Todas estão em `sql/03_kpis.sql`. Cada KPI segue o mesmo formato. Primeiro vêm a pergunta, a fórmula e o motivo. Depois a **consulta principal**, que dá o número do cartão, e uma ou mais **consultas de detalhe**, que dão o recorte do gráfico. O resultado obtido fica comentado acima de cada consulta.

| KPI | Consulta principal | Detalhe | Conceitos da disciplina usados |
|---|---|---|---|
| 1 | 1.a `SUM` filtrado por status | 1.b evolução mensal, 1.c participação por categoria | CTE, `LAG() OVER`, subquery escalar |
| 2 | 2.a receita ÷ vendas | 2.b ranking de lojas contra a média | CTE, `CASE WHEN`, subquery escalar |
| 3 | 3.a margem real x potencial | 3.b margem por categoria | agregação condicional |
| 4 | 4.a taxa, canceladas, devolvidas e R$ perdido | 4.b semáforo por loja, 4.c concentração nas lojas críticas | `SUM(condição)`, `CASE`, CTE + `INNER JOIN` |
| 5 | 5.a desconto em R$ e % | 5.b faixas de desconto, 5.c segmentos, 5.d simulação do teto de 5% | `GROUP BY`, `COUNT(DISTINCT)`, CTE de simulação |

Alguns detalhes de implementação que costumam gerar pergunta:

- **`SUM(status = 'Cancelada')`.** No MySQL uma comparação devolve 1 ou 0, então somá-la conta as linhas que atendem à condição. É o mesmo que `SUM(CASE WHEN status = 'Cancelada' THEN 1 ELSE 0 END)`, só que mais curto.
- **Ticket como `SUM / COUNT` e não `AVG`.** Os dois dão o mesmo valor aqui, porque cada linha é uma venda. `SUM / COUNT` deixa explícito que é receita dividida por vendas, a definição de ticket.
- **Margem em % calculada sobre a soma.** `SUM(margem) / SUM(receita)` pondera pelo tamanho da venda. A média das margens de cada linha daria o mesmo peso a uma meia e a uma jaqueta.
- **`LAG()` na série mensal.** A window function lê o mês anterior sem colapsar as linhas, coisa que um `GROUP BY` não consegue.
- **Simulação 5.d.** Ela supõe que o volume não muda com o teto de 5%. A premissa vem da consulta 5.b: com desconto, o cliente levou **menos** itens por venda (1,49) do que sem desconto (1,69).

## Questão 3. O dashboard

`dashboard/index.html` é um HTML com gráficos em SVG desenhados por JavaScript puro. Não depende de biblioteca nem de internet. O enunciado diz que não é preciso conexão automática com o banco. Mesmo assim, os números vêm do banco pelo `gerar_dashboard.sh`, então o painel nunca diverge do SQL.

A leitura vai de cima para baixo:

1. **Cabeçalho.** Título, contexto do negócio e o tamanho da base (lojas, produtos, clientes, vendas e período).
2. **Cinco cartões de KPI.** Cada um traz o valor e um complemento: a curva mensal no KPI 1, a melhor loja no KPI 2, a régua contra o teto de 42% no KPI 3 e um alerta com ícone nos KPIs 4 e 5.
3. **A descoberta.** Uma faixa com a principal conclusão: o desconto não está comprando volume.
4. **O que explica os números.** Sete gráficos, cada um marcado com o KPI que detalha:
   - receita mensal com a média e o trecho de queda destacado (KPI 1)
   - receita por categoria (KPI 1)
   - ticket por loja contra a média da rede (KPI 2)
   - taxa de perda por loja, com semáforo crítico, atenção e OK (KPI 4)
   - composição de cada R$ 100, comparando o teto sem desconto com o real (KPI 3)
   - margem por faixa de desconto, com os itens por venda de cada faixa (KPI 5)
   - quem recebe desconto, por segmento de cliente (KPI 5)
5. **Recomendações.** Três ações, cada uma com o impacto em reais e o KPI que vai medir o resultado.
6. **Como os dados foram tratados.** Os quatro passos, da auditoria ao painel.

Cuidados de visualização aplicados:

- Todo gráfico tem tooltip ao passar o mouse e um botão **Tabela** que troca o gráfico pelos números exatos.
- Status (crítico, atenção, OK) sempre vem com ícone e texto, nunca só com cor.
- Há tema claro e escuro (botão no canto superior).
- O layout é responsivo, e pela impressão do navegador sai um PDF limpo.
- Nenhum gráfico usa dois eixos. Quando duas medidas têm escalas diferentes, como margem e itens por venda, a segunda vira rótulo.

## Questão 4. Interpretação e recomendações

### Principais resultados

1. **O desconto não gera volume, só come margem.** Vendas sem desconto têm 1,69 itens por venda e 42,0% de margem. Com 15% de desconto, a margem é 31,8% e a quantidade não sobe (1,53). Cada 5 pontos de desconto tiram cerca de 3 pontos de margem. Como todo produto tem 42% de margem de catálogo, os R$ 2.689,35 concedidos saíram direto do lucro.
2. **O desconto vai para o cliente errado.** O cliente Premium gasta R$ 980,95 por cliente e recebe desconto em 47,9% das compras. O Regular gasta R$ 753,12 e recebe em 60,7%.
3. **A perda se concentra em duas lojas.** Boqueirão (14,5%) e Estação (14,1%) perdem o dobro de Centro (6,8%) e Norte (6,9%). Juntas, têm 35% dos pedidos e 49,6% da receita perdida (R$ 2.919,15 de R$ 5.884,70).
4. **O segundo semestre perdeu valor por venda, não clientes.** Setembro e outubro mantiveram 35 e 32 vendas, perto da média, mas o ticket caiu para R$ 112,91 contra R$ 158,66 no ano.
5. **As lojas de Curitiba vendem barato.** Estação, Centro e Boqueirão ficam abaixo do ticket médio da rede. Oeste, em Araucária, lidera com R$ 191,21 e 1,74 itens por venda.

### Recomendações

| # | Ação | Fundamento nos dados | Impacto | KPI que mede |
|---|---|---|---|---|
| 1 | **Teto de 5% de desconto, liberado só para Premium** | 5.b: desconto não aumenta itens por venda. 5.c: o desconto vai mais para quem gasta menos | +R$ 1.367,35 de margem (117 vendas). Margem de 38,96% para 40,54% | KPI 3 e KPI 5 |
| 2 | Plano de perdas em Boqueirão e Estação: motivo obrigatório para todo cancelamento e devolução, e conferência do pedido antes de fechar a venda | 4.b e 4.c: as duas lojas concentram metade da receita perdida | até R$ 2.919,15 em jogo. Meta: chegar à taxa da rede (10,28%) | KPI 4 |
| 3 | Recuperar o ticket com kits e venda casada nas lojas de Curitiba, usando a prática da loja Oeste | 1.b e 2.b: ticket caiu em set/out e as lojas de Curitiba estão abaixo da média | volta ao ticket médio de R$ 158,66 | KPI 2 |

## Questão 5. Roteiro do pitch (3 minutos)

| Tempo | Bloco | Fala |
|---|---|---|
| 0:00 a 0:30 | Contexto | "Somos a equipe de dados da rede. São seis lojas, 60 clientes e 360 vendas de janeiro a outubro. A base estava íntegra, então o trabalho foi transformar venda em decisão." |
| 0:30 a 1:15 | Indicadores | Mostrar os cinco cartões. "Faturamos R$ 51 mil líquidos, com ticket de R$ 158 e margem de 39%. Perdemos 10% das vendas em cancelamento e devolução, e demos R$ 2,7 mil de desconto." |
| 1:15 a 2:15 | Descobertas | Mostrar a margem por faixa de desconto. "Quem compra sem desconto leva mais itens. O desconto não trouxe volume. Ele só tirou margem, e foi mais para quem menos compra." Depois a taxa de perda: "Boqueirão e Estação concentram metade do que perdemos." |
| 2:15 a 3:00 | Recomendação | Mostrar o cartão azul. "Propomos um teto de 5% de desconto, só para Premium. Com o mesmo volume, são R$ 1.367 a mais de margem no período, e a margem sobe para 40,5%. O KPI 3 mostra se funcionou no mês seguinte." |

## Perguntas técnicas prováveis

**Por que criar uma VIEW e não repetir os JOINs em cada consulta?** A regra de negócio fica num lugar só. Os cinco KPIs leem a mesma definição de receita, desconto e margem. Um erro de fórmula, se houver, é corrigido uma vez.

**Por que não apagar as vendas canceladas na limpeza?** Porque elas são o próprio KPI 4. A VIEW mantém todas as 360 linhas e marca `venda_concluida`. Cada KPI decide se filtra.

**A devolvida não gerou receita antes de voltar?** Gerou, mas o dinheiro foi estornado. Para o resultado do período ela vale zero, por isso fica fora da receita, junto com a cancelada.

**Por que "margem estimada"?** A base só tem o custo do produto. Frete, imposto, comissão e aluguel ficam de fora, então é margem bruta, não lucro.

**Como você sabe que o desconto não aumenta volume?** Consulta 5.b. A média de itens por venda sem desconto (1,69) é maior que em qualquer faixa com desconto (1,35, 1,60 e 1,53).

**Qual a diferença entre `WHERE` e `HAVING` na auditoria A9?** `WHERE` filtra linhas antes do agrupamento. `HAVING` filtra grupos depois, por isso a contagem de repetições (`COUNT(*) > 1`) só pode estar no `HAVING`.

**E se a rede quisesse ver só uma loja?** Basta um `WHERE loja = '...'` sobre a VIEW. As fórmulas não mudam.
