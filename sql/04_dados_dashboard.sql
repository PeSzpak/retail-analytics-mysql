-- =====================================================================
-- RETAIL ANALYTICS | 04 - Exportação dos KPIs para o dashboard
-- Banco de Dados II - Data Analytics Challenge | MySQL 8.0+
--
-- Gera UM documento JSON com os mesmos números do script 03, usando
-- JSON_OBJECT e JSON_ARRAYAGG. O script scripts/gerar_dashboard.sh roda
-- esta consulta e grava o resultado em dashboard/dados.js, então nenhum
-- número do painel é digitado à mão: ele vem direto do banco.
-- JSON_ARRAYAGG não garante ordem; a ordenação é feita no dashboard.
-- =====================================================================
USE retail_analytics;

WITH
concluidas AS (
  SELECT * FROM vw_vendas_tratadas WHERE venda_concluida = 1
),
totais AS (
  SELECT
    (SELECT ROUND(SUM(receita_liquida), 2) FROM concluidas)                               AS receita_liquida,
    (SELECT ROUND(SUM(receita_bruta), 2) FROM concluidas)                                 AS receita_bruta,
    (SELECT COUNT(*) FROM concluidas)                                                     AS vendas_concluidas,
    (SELECT SUM(quantidade) FROM concluidas)                                              AS itens_vendidos,
    (SELECT ROUND(SUM(receita_liquida) / COUNT(*), 2) FROM concluidas)                    AS ticket_medio,
    (SELECT ROUND(SUM(margem_bruta), 2) FROM concluidas)                                  AS margem_bruta,
    (SELECT ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 2) FROM concluidas)     AS margem_pct,
    (SELECT ROUND(100 * (SUM(receita_bruta) - SUM(custo_total)) / SUM(receita_bruta), 2) FROM concluidas) AS margem_potencial_pct,
    (SELECT COUNT(*) FROM vw_vendas_tratadas)                                             AS total_vendas,
    (SELECT SUM(venda_concluida = 0) FROM vw_vendas_tratadas)                             AS vendas_perdidas,
    (SELECT SUM(status = 'Cancelada') FROM vw_vendas_tratadas)                            AS canceladas,
    (SELECT SUM(status = 'Devolvida') FROM vw_vendas_tratadas)                            AS devolvidas,
    (SELECT ROUND(100 * SUM(venda_concluida = 0) / COUNT(*), 2) FROM vw_vendas_tratadas)  AS taxa_perda_pct,
    (SELECT ROUND(SUM(CASE WHEN venda_concluida = 0 THEN receita_liquida ELSE 0 END), 2) FROM vw_vendas_tratadas) AS receita_perdida,
    (SELECT ROUND(SUM(valor_desconto), 2) FROM concluidas)                                AS desconto_concedido,
    (SELECT ROUND(100 * SUM(valor_desconto) / SUM(receita_bruta), 2) FROM concluidas)     AS desconto_sobre_bruta_pct,
    (SELECT ROUND(100 * SUM(desconto_percentual > 0) / COUNT(*), 1) FROM concluidas)      AS vendas_com_desconto_pct,
    (SELECT SUM(desconto_percentual > 5) FROM concluidas)                                 AS sim_vendas_afetadas,
    (SELECT ROUND(SUM(CASE WHEN desconto_percentual > 5 THEN receita_bruta * (desconto_percentual - 5) / 100 ELSE 0 END), 2) FROM concluidas) AS sim_ganho_margem,
    (SELECT MIN(data_venda) FROM vw_vendas_tratadas)                                      AS periodo_inicio,
    (SELECT MAX(data_venda) FROM vw_vendas_tratadas)                                      AS periodo_fim
),
mensal AS (
  SELECT mes_referencia,
         ROUND(SUM(receita_liquida), 2)            AS receita_liquida,
         COUNT(*)                                  AS vendas,
         ROUND(SUM(receita_liquida) / COUNT(*), 2) AS ticket_medio
  FROM concluidas
  GROUP BY mes_referencia
),
categorias AS (
  SELECT categoria,
         ROUND(SUM(receita_liquida), 2)                          AS receita_liquida,
         SUM(quantidade)                                         AS itens,
         ROUND(SUM(margem_bruta), 2)                             AS margem_bruta,
         ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 1) AS margem_pct
  FROM concluidas
  GROUP BY categoria
),
lojas AS (
  SELECT t.loja, t.cidade_loja, t.total_vendas, t.canceladas, t.devolvidas,
         t.taxa_perda_pct, t.receita_perdida,
         c.vendas_concluidas, c.receita_liquida, c.ticket_medio, c.itens_por_venda, c.margem_pct
  FROM (
    SELECT loja, cidade_loja,
           COUNT(*)                                            AS total_vendas,
           SUM(status = 'Cancelada')                           AS canceladas,
           SUM(status = 'Devolvida')                           AS devolvidas,
           ROUND(100 * SUM(venda_concluida = 0) / COUNT(*), 1) AS taxa_perda_pct,
           ROUND(SUM(CASE WHEN venda_concluida = 0 THEN receita_liquida ELSE 0 END), 2) AS receita_perdida
    FROM vw_vendas_tratadas
    GROUP BY loja, cidade_loja
  ) t
  INNER JOIN (
    SELECT loja,
           COUNT(*)                                                AS vendas_concluidas,
           ROUND(SUM(receita_liquida), 2)                          AS receita_liquida,
           ROUND(SUM(receita_liquida) / COUNT(*), 2)               AS ticket_medio,
           ROUND(SUM(quantidade) / COUNT(*), 2)                    AS itens_por_venda,
           ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 1) AS margem_pct
    FROM concluidas
    GROUP BY loja
  ) c ON c.loja = t.loja
),
faixas AS (
  SELECT desconto_percentual,
         COUNT(*)                                                AS vendas,
         ROUND(AVG(quantidade), 2)                               AS itens_por_venda,
         ROUND(SUM(receita_liquida) / COUNT(*), 2)               AS ticket_medio,
         ROUND(SUM(valor_desconto), 2)                           AS desconto_concedido,
         ROUND(100 * SUM(margem_bruta) / SUM(receita_liquida), 1) AS margem_pct
  FROM concluidas
  GROUP BY desconto_percentual
),
segmentos AS (
  SELECT segmento,
         COUNT(DISTINCT cliente_id)                                  AS clientes,
         ROUND(SUM(receita_liquida), 2)                              AS receita_liquida,
         ROUND(SUM(receita_liquida) / COUNT(DISTINCT cliente_id), 2) AS receita_por_cliente,
         ROUND(100 * SUM(desconto_percentual > 0) / COUNT(*), 1)     AS compras_com_desconto_pct,
         ROUND(SUM(valor_desconto), 2)                               AS desconto_concedido
  FROM concluidas
  GROUP BY segmento
)
SELECT JSON_OBJECT(
  'totais', (SELECT JSON_OBJECT(
      'receita_liquida', receita_liquida, 'receita_bruta', receita_bruta,
      'vendas_concluidas', vendas_concluidas, 'itens_vendidos', itens_vendidos,
      'ticket_medio', ticket_medio, 'margem_bruta', margem_bruta,
      'margem_pct', margem_pct, 'margem_potencial_pct', margem_potencial_pct,
      'total_vendas', total_vendas, 'vendas_perdidas', vendas_perdidas,
      'canceladas', canceladas, 'devolvidas', devolvidas,
      'taxa_perda_pct', taxa_perda_pct, 'receita_perdida', receita_perdida,
      'desconto_concedido', desconto_concedido, 'desconto_sobre_bruta_pct', desconto_sobre_bruta_pct,
      'vendas_com_desconto_pct', vendas_com_desconto_pct,
      'sim_vendas_afetadas', sim_vendas_afetadas, 'sim_ganho_margem', sim_ganho_margem,
      'periodo_inicio', periodo_inicio, 'periodo_fim', periodo_fim) FROM totais),
  'mensal', (SELECT JSON_ARRAYAGG(JSON_OBJECT('mes', mes_referencia, 'receita_liquida', receita_liquida,
              'vendas', vendas, 'ticket_medio', ticket_medio)) FROM mensal),
  'categorias', (SELECT JSON_ARRAYAGG(JSON_OBJECT('categoria', categoria, 'receita_liquida', receita_liquida,
              'itens', itens, 'margem_bruta', margem_bruta, 'margem_pct', margem_pct))
              FROM categorias),
  'lojas', (SELECT JSON_ARRAYAGG(JSON_OBJECT('loja', loja, 'cidade', cidade_loja, 'total_vendas', total_vendas,
              'canceladas', canceladas, 'devolvidas', devolvidas, 'taxa_perda_pct', taxa_perda_pct,
              'receita_perdida', receita_perdida, 'vendas_concluidas', vendas_concluidas,
              'receita_liquida', receita_liquida, 'ticket_medio', ticket_medio,
              'itens_por_venda', itens_por_venda, 'margem_pct', margem_pct))
              FROM lojas),
  'faixas_desconto', (SELECT JSON_ARRAYAGG(JSON_OBJECT('desconto_pct', desconto_percentual, 'vendas', vendas,
              'itens_por_venda', itens_por_venda, 'ticket_medio', ticket_medio,
              'desconto_concedido', desconto_concedido, 'margem_pct', margem_pct))
              FROM faixas),
  'segmentos', (SELECT JSON_ARRAYAGG(JSON_OBJECT('segmento', segmento, 'clientes', clientes,
              'receita_liquida', receita_liquida, 'receita_por_cliente', receita_por_cliente,
              'compras_com_desconto_pct', compras_com_desconto_pct, 'desconto_concedido', desconto_concedido))
              FROM segmentos)
) AS dados_dashboard;
