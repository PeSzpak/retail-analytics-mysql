-- =====================================================================
-- RETAIL ANALYTICS | 03 - Os 5 KPIs (Questões 1 e 2)
-- Banco de Dados II - Data Analytics Challenge | MySQL 8.0+
--
-- Pré-requisito: 01_base_retail_analytics.sql e 02_tratamento_dos_dados.sql
-- (este script consulta a VIEW vw_vendas_tratadas criada no passo 02).
--
-- Cada KPI tem o mesmo formato:
--   * Pergunta de negócio que ele responde
--   * Fórmula
--   * Consulta PRINCIPAL  -> o número que vai no cartão do dashboard
--   * Consulta de DETALHE -> o recorte que explica o número (gráfico)
--   * Resultado obtido e leitura
--
-- Período analisado: 01/01/2026 a 31/10/2026 (10 meses, 360 vendas).
--
-- | #  | KPI                         | Responde                                   |
-- |----|-----------------------------|--------------------------------------------|
-- | 1  | Receita líquida             | Quanto a rede faturou de fato e a tendência |
-- | 2  | Ticket médio por loja       | Quanto vale cada venda e quem vende melhor |
-- | 3  | Margem bruta estimada       | Quanto sobra depois do custo do produto    |
-- | 4  | Taxa de perda de vendas     | Quanto se perde em cancelamento/devolução  |
-- | 5  | Impacto do desconto         | O desconto gera volume ou só come margem?  |
-- =====================================================================
USE retail_analytics;


-- =====================================================================
-- KPI 1 - RECEITA LÍQUIDA
-- ---------------------------------------------------------------------
-- Pergunta : quanto a rede realmente faturou e o faturamento cresce ou cai?
-- Fórmula  : SUM(quantidade * preco_unitario * (1 - desconto/100))
--            apenas vendas com status 'Concluída'
-- Por que  : é o dinheiro que entrou. Receita bruta ignora o desconto e
--            vendas canceladas/devolvidas não geraram caixa.
-- =====================================================================

-- 1.a Principal
-- Resultado: receita_liquida 51.248,65 | receita_bruta 53.938,00
--            | vendas_concluidas 323 | itens_vendidos 512
SELECT
  ROUND(SUM(receita_liquida), 2) AS receita_liquida,
  ROUND(SUM(receita_bruta), 2)   AS receita_bruta,
  COUNT(*)                       AS vendas_concluidas,
  SUM(quantidade)                AS itens_vendidos
FROM vw_vendas_tratadas
WHERE venda_concluida = 1;

-- 1.b Detalhe: evolução mensal com variação contra o mês anterior.
--     LAG() é uma window function: lê a linha anterior sem colapsar o
--     resultado, como um GROUP BY faria.
-- Resultado: pico em mai (6.967,20) e jun (6.905,20). Set (3.872,60) e
--            out (3.692,70) são os dois piores meses depois de fevereiro,
--            com quedas de -30,5% e -4,6%. A média mensal é 5.124,87.
--            O número de vendas em set/out (35 e 32) segue na média; o que
--            caiu foi o valor de cada venda (ticket de 112,91, contra 158,66 na
--            média), com menos itens por pedido e produtos mais baratos.
WITH receita_mensal AS (
  SELECT mes_referencia,
         ROUND(SUM(receita_liquida), 2) AS receita_liquida,
         COUNT(*)                       AS vendas_concluidas
  FROM vw_vendas_tratadas
  WHERE venda_concluida = 1
  GROUP BY mes_referencia
)
SELECT mes_referencia,
       receita_liquida,
       vendas_concluidas,
       ROUND(100 * (receita_liquida - LAG(receita_liquida) OVER (ORDER BY mes_referencia))
                 / LAG(receita_liquida) OVER (ORDER BY mes_referencia), 1) AS variacao_pct
FROM receita_mensal
ORDER BY mes_referencia;

-- 1.c Detalhe: participação de cada categoria na receita.
-- Resultado: Vestuário 30,3% | Calçados 28,4% | Eletrônicos 22,1%
--            | Acessórios 19,2%
SELECT categoria,
       ROUND(SUM(receita_liquida), 2) AS receita_liquida,
       SUM(quantidade)                AS itens_vendidos,
       ROUND(100 * SUM(receita_liquida)
                 / (SELECT SUM(receita_liquida) FROM vw_vendas_tratadas WHERE venda_concluida = 1), 1) AS participacao_pct
FROM vw_vendas_tratadas
WHERE venda_concluida = 1
GROUP BY categoria
ORDER BY receita_liquida DESC;


-- =====================================================================
-- KPI 2 - TICKET MÉDIO (por loja)
-- ---------------------------------------------------------------------
-- Pergunta : quanto vale, em média, cada venda concluída, e quais lojas
--            vendem "melhor" e não só "mais"?
-- Fórmula  : receita líquida / número de vendas concluídas
-- Por que  : separa volume de valor. Uma loja pode ter muitos pedidos e
--            ainda assim faturar pouco por pedido.
-- =====================================================================

-- 2.a Principal
-- Resultado: ticket_medio 158,66
SELECT ROUND(SUM(receita_liquida) / COUNT(*), 2) AS ticket_medio
FROM vw_vendas_tratadas
WHERE venda_concluida = 1;

-- 2.b Detalhe: ranking das lojas com ticket, volume e classificação
--     contra a média da rede (CASE + subquery escalar).
-- Resultado:
--   Oeste        191,21  ACIMA DA MÉDIA   (50 vendas)
--   Shopping Sul 176,55  ACIMA DA MÉDIA   (56 vendas, maior receita)
--   Norte        166,63  ACIMA DA MÉDIA
--   Estação      142,55  ABAIXO DA MÉDIA  (mais pedidos: 61, ticket baixo)
--   Centro       142,02  ABAIXO DA MÉDIA
--   Boqueirão    133,97  ABAIXO DA MÉDIA  (menor receita da rede)
WITH por_loja AS (
  SELECT loja,
         cidade_loja,
         COUNT(*)                                  AS vendas_concluidas,
         ROUND(SUM(receita_liquida), 2)            AS receita_liquida,
         ROUND(SUM(receita_liquida) / COUNT(*), 2) AS ticket_medio,
         ROUND(SUM(quantidade) / COUNT(*), 2)      AS itens_por_venda
  FROM vw_vendas_tratadas
  WHERE venda_concluida = 1
  GROUP BY loja, cidade_loja
)
SELECT loja,
       cidade_loja,
       vendas_concluidas,
       receita_liquida,
       ticket_medio,
       itens_por_venda,
       CASE
         WHEN ticket_medio >= (SELECT SUM(receita_liquida) / COUNT(*) FROM vw_vendas_tratadas WHERE venda_concluida = 1)
           THEN 'ACIMA DA MÉDIA'
         ELSE 'ABAIXO DA MÉDIA'
       END AS posicao
FROM por_loja
ORDER BY ticket_medio DESC;


-- =====================================================================
-- KPI 3 - MARGEM BRUTA ESTIMADA
-- ---------------------------------------------------------------------
-- Pergunta : de cada R$ 100 vendidos, quanto sobra depois de pagar o
--            custo do produto?
-- Fórmula  : (receita líquida - quantidade * custo_unitario) / receita líquida
-- Por que  : faturar muito com margem baixa não paga a operação.
--            "Estimada" porque a base não traz frete, imposto nem comissão.
-- =====================================================================

-- 3.a Principal
-- Resultado: margem_bruta 19.964,61 | margem_pct 38,96%
--            | margem_potencial_pct 42,00% (se nada fosse vendido com desconto)
SELECT
  ROUND(SUM(margem_bruta), 2)                                     AS margem_bruta,
  ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 2)        AS margem_pct,
  ROUND(100 * (SUM(receita_bruta) - SUM(custo_total)) / SUM(receita_bruta), 2) AS margem_potencial_pct
FROM vw_vendas_tratadas
WHERE venda_concluida = 1;

-- 3.b Detalhe: margem por categoria.
-- Resultado: todas entre 38,7% e 39,2%. A margem quase não muda de uma
--            categoria para outra, porque todo produto tem 42% de margem
--            de catálogo (ver auditoria A10 no script 02). Logo, o que
--            separa a margem real dos 42% não é o mix, é o desconto (KPI 5).
SELECT categoria,
       ROUND(SUM(receita_liquida), 2)                          AS receita_liquida,
       ROUND(SUM(margem_bruta), 2)                             AS margem_bruta,
       ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 1) AS margem_pct
FROM vw_vendas_tratadas
WHERE venda_concluida = 1
GROUP BY categoria
ORDER BY margem_bruta DESC;


-- =====================================================================
-- KPI 4 - TAXA DE PERDA DE VENDAS (cancelamento + devolução)
-- ---------------------------------------------------------------------
-- Pergunta : de tudo que foi vendido, quanto não virou receita e onde
--            isso se concentra?
-- Fórmula  : vendas canceladas ou devolvidas / total de vendas
-- Por que  : cada venda perdida já consumiu atendimento, estoque e
--            logística. É receita que a loja "quase" teve.
-- =====================================================================

-- 4.a Principal
-- Resultado: taxa_perda_pct 10,28% (37 de 360) | canceladas 22
--            | devolvidas 15 | receita_perdida 5.884,70
SELECT
  ROUND(100 * SUM(venda_concluida = 0) / COUNT(*), 2)              AS taxa_perda_pct,
  SUM(venda_concluida = 0)                                         AS vendas_perdidas,
  SUM(status = 'Cancelada')                                        AS canceladas,
  SUM(status = 'Devolvida')                                        AS devolvidas,
  ROUND(SUM(CASE WHEN venda_concluida = 0 THEN receita_liquida ELSE 0 END), 2) AS receita_perdida
FROM vw_vendas_tratadas;

-- 4.b Detalhe: perda por loja, com semáforo contra a taxa da rede.
-- Resultado:
--   Boqueirão    14,5%  CRÍTICO  (6 cancel. + 2 devol.)
--   Estação      14,1%  CRÍTICO  (6 cancel. + 4 devol., maior perda em R$)
--   Shopping Sul 11,1%  ATENÇÃO
--   Oeste         7,4%  OK
--   Norte         6,9%  OK
--   Centro        6,8%  OK
--   Boqueirão e Estação perdem o dobro de Centro e Norte.
WITH perdas AS (
  SELECT loja,
         COUNT(*)                                   AS total_vendas,
         SUM(status = 'Cancelada')                  AS canceladas,
         SUM(status = 'Devolvida')                  AS devolvidas,
         ROUND(100 * SUM(venda_concluida = 0) / COUNT(*), 1) AS taxa_perda_pct,
         ROUND(SUM(CASE WHEN venda_concluida = 0 THEN receita_liquida ELSE 0 END), 2) AS receita_perdida
  FROM vw_vendas_tratadas
  GROUP BY loja
)
SELECT loja, total_vendas, canceladas, devolvidas, taxa_perda_pct, receita_perdida,
       CASE
         WHEN taxa_perda_pct >= 13 THEN 'CRÍTICO'
         WHEN taxa_perda_pct >= 10 THEN 'ATENÇÃO'
         ELSE 'OK'
       END AS semaforo
FROM perdas
ORDER BY taxa_perda_pct DESC;

-- 4.c Concentração: quanto da receita perdida está nas lojas CRÍTICAS.
-- Resultado: 2 lojas | 35,0% dos pedidos | 2.919,15 perdidos
--            | 49,6% de toda a receita perdida da rede
WITH taxa_loja AS (
  SELECT loja, 100 * SUM(venda_concluida = 0) / COUNT(*) AS taxa_perda_pct
  FROM vw_vendas_tratadas
  GROUP BY loja
)
SELECT
  COUNT(DISTINCT t.loja)                                                    AS lojas_criticas,
  ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM vw_vendas_tratadas), 1)      AS pedidos_pct,
  ROUND(SUM(CASE WHEN v.venda_concluida = 0 THEN v.receita_liquida ELSE 0 END), 2) AS receita_perdida,
  ROUND(100 * SUM(CASE WHEN v.venda_concluida = 0 THEN v.receita_liquida ELSE 0 END)
            / (SELECT SUM(receita_liquida) FROM vw_vendas_tratadas WHERE venda_concluida = 0), 1) AS receita_perdida_pct
FROM vw_vendas_tratadas v
INNER JOIN taxa_loja t ON t.loja = v.loja
WHERE t.taxa_perda_pct >= 13;


-- =====================================================================
-- KPI 5 - IMPACTO DO DESCONTO
-- ---------------------------------------------------------------------
-- Pergunta : o desconto está comprando volume ou só entregando margem?
-- Fórmula  : valor do desconto / receita bruta  (vendas concluídas)
--            + margem e itens por venda em cada faixa de desconto
-- Por que  : desconto só se justifica se o cliente leva mais. Se a
--            quantidade não sobe, é dinheiro deixado na mesa.
-- =====================================================================

-- 5.a Principal
-- Resultado: desconto_concedido 2.689,35 | desconto_sobre_bruta 4,99%
--            | vendas_com_desconto 53,9% (174 de 323)
SELECT
  ROUND(SUM(valor_desconto), 2)                                   AS desconto_concedido,
  ROUND(100 * SUM(valor_desconto) / SUM(receita_bruta), 2)        AS desconto_sobre_bruta_pct,
  ROUND(100 * SUM(desconto_percentual > 0) / COUNT(*), 1)         AS vendas_com_desconto_pct
FROM vw_vendas_tratadas
WHERE venda_concluida = 1;

-- 5.b Detalhe: o que acontece em cada faixa de desconto.
-- Resultado:
--   faixa  vendas  itens/venda  ticket   margem
--    0%     149      1,69      184,55   42,0%
--    5%      57      1,35      143,38   38,9%
--   10%      58      1,60      129,21   35,6%
--   15%      59      1,53      137,01   31,8%
-- Leitura: quem compra SEM desconto leva MAIS itens por venda (1,69)
--          do que qualquer faixa com desconto. O desconto não aumentou o
--          volume, e cada 5 p.p. a mais tira cerca de 3 p.p. de margem.
SELECT CONCAT(ROUND(desconto_percentual), '%')                    AS faixa_desconto,
       COUNT(*)                                                   AS vendas,
       ROUND(AVG(quantidade), 2)                                  AS itens_por_venda,
       ROUND(SUM(receita_liquida) / COUNT(*), 2)                  AS ticket_medio,
       ROUND(SUM(valor_desconto), 2)                              AS desconto_concedido,
       ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 1)   AS margem_pct
FROM vw_vendas_tratadas
WHERE venda_concluida = 1
GROUP BY desconto_percentual
ORDER BY desconto_percentual;

-- 5.c Detalhe: quem recebe o desconto (segmento de cliente).
-- Resultado: Premium recebe desconto em 47,9% das compras, Novo em
--            56,7% e Regular em 60,7%. O desconto vai mais para quem
--            menos fatura por cliente (Regular: 753,12 por cliente contra
--            980,95 do Premium), sem critério de fidelização.
SELECT segmento,
       COUNT(DISTINCT cliente_id)                                   AS clientes,
       ROUND(SUM(receita_liquida) / COUNT(DISTINCT cliente_id), 2)  AS receita_por_cliente,
       ROUND(100 * SUM(desconto_percentual > 0) / COUNT(*), 1)      AS compras_com_desconto_pct,
       ROUND(SUM(valor_desconto), 2)                                AS desconto_concedido
FROM vw_vendas_tratadas
WHERE venda_concluida = 1
GROUP BY segmento
ORDER BY receita_por_cliente DESC;

-- 5.d Simulação para a recomendação: e se o desconto máximo fosse 5%?
--     Premissa: o volume não muda, o que é sustentado pelo 5.b (com
--     desconto o cliente NÃO levou mais itens).
-- Resultado: 117 vendas afetadas | +1.367,35 de margem (+6,8%)
--            | margem sobe de 38,96% para 40,54%
WITH simulacao AS (
  SELECT
    SUM(margem_bruta)    AS margem_atual,
    SUM(receita_liquida) AS receita_atual,
    SUM(CASE WHEN desconto_percentual > 5
             THEN receita_bruta * (desconto_percentual - 5) / 100 ELSE 0 END) AS ganho,
    SUM(desconto_percentual > 5) AS vendas_afetadas
  FROM vw_vendas_tratadas
  WHERE venda_concluida = 1
)
SELECT vendas_afetadas,
       ROUND(ganho, 2)                                                  AS ganho_margem,
       ROUND(100 * ganho / margem_atual, 1)                             AS ganho_pct,
       ROUND(100 * margem_atual / receita_atual, 2)                     AS margem_atual_pct,
       ROUND(100 * (margem_atual + ganho) / (receita_atual + ganho), 2) AS margem_simulada_pct
FROM simulacao;
