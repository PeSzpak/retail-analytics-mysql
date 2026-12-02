-- =====================================================================
-- RETAIL ANALYTICS | 02 - Auditoria e tratamento dos dados
-- Banco de Dados II - Data Analytics Challenge | MySQL 8.0+
--
-- Pré-requisito: rodar antes 01_base_retail_analytics.sql
--
-- Antes de calcular qualquer KPI, a base passa por duas etapas:
--   PARTE A - auditoria: o dado é confiável? (domínio, nulos, órfãos,
--             duplicidade, faixas válidas, período coberto)
--   PARTE B - tratamento: regras de negócio gravadas numa VIEW
--             (vw_vendas_tratadas), que vira a única fonte dos KPIs.
--   PARTE C - conciliação: a VIEW bate com a tabela original?
-- =====================================================================
USE retail_analytics;


-- =====================================================================
-- PARTE A - AUDITORIA DA BASE
-- =====================================================================

-- A1. Volume por tabela (esperado: 6 lojas, 12 produtos, 60 clientes,
--     360 vendas)
SELECT 'lojas'    AS tabela, COUNT(*) AS total FROM lojas
UNION ALL SELECT 'produtos', COUNT(*) FROM produtos
UNION ALL SELECT 'clientes', COUNT(*) FROM clientes
UNION ALL SELECT 'vendas',   COUNT(*) FROM vendas;


-- A2. Domínio do status. Define quais vendas viram receita.
--     Resultado: Concluída 323 | Cancelada 22 | Devolvida 15
SELECT status, COUNT(*) AS qtd_vendas
FROM vendas
GROUP BY status
ORDER BY qtd_vendas DESC;


-- A3. Período coberto. Resultado: 2026-01-01 a 2026-10-31 (10 meses)
SELECT MIN(data_venda)                                  AS primeira_venda,
       MAX(data_venda)                                  AS ultima_venda,
       COUNT(DISTINCT DATE_FORMAT(data_venda, '%Y-%m')) AS meses
FROM vendas;


-- A4. Faixas válidas: quantidade > 0, preço > 0, desconto entre 0 e 100.
--     Resultado: 0 linhas fora da faixa.
SELECT COUNT(*) AS linhas_invalidas
FROM vendas
WHERE quantidade <= 0
   OR preco_unitario <= 0
   OR desconto_percentual NOT BETWEEN 0 AND 100;


-- A5. Política de desconto praticada. Só existem 4 faixas: 0, 5, 10, 15%.
--     Resultado: 0% 167 | 5% 60 | 10% 63 | 15% 70
SELECT desconto_percentual, COUNT(*) AS qtd_vendas
FROM vendas
GROUP BY desconto_percentual
ORDER BY desconto_percentual;


-- A6. Preço praticado x preço de catálogo. Se divergisse, o desconto
--     "real" seria diferente do desconto_percentual informado.
--     Resultado: 0 divergências, preco_unitario = preco_catalogo sempre.
SELECT COUNT(*) AS precos_divergentes
FROM vendas v
INNER JOIN produtos p ON p.id = v.produto_id
WHERE v.preco_unitario <> p.preco_catalogo;


-- A7. Integridade referencial (órfãos). As FKs já impedem isso, mas a
--     conferência documenta que nenhuma venda se perde num INNER JOIN.
--     Resultado: 0 | 0 | 0
SELECT
  (SELECT COUNT(*) FROM vendas v LEFT JOIN lojas l    ON l.id = v.loja_id    WHERE l.id IS NULL) AS sem_loja,
  (SELECT COUNT(*) FROM vendas v LEFT JOIN produtos p ON p.id = v.produto_id WHERE p.id IS NULL) AS sem_produto,
  (SELECT COUNT(*) FROM vendas v LEFT JOIN clientes c ON c.id = v.cliente_id WHERE c.id IS NULL) AS sem_cliente;


-- A8. Cadastros sem movimento (clientes que nunca compraram, produtos
--     nunca vendidos). Resultado: 0 | 0, toda a base tem giro.
SELECT
  (SELECT COUNT(*) FROM clientes c WHERE NOT EXISTS (SELECT 1 FROM vendas v WHERE v.cliente_id = c.id)) AS clientes_sem_compra,
  (SELECT COUNT(*) FROM produtos p WHERE NOT EXISTS (SELECT 1 FROM vendas v WHERE v.produto_id = p.id)) AS produtos_sem_venda;


-- A9. Possíveis duplicidades: mesma data, loja, produto, cliente e
--     quantidade lançados mais de uma vez. Resultado: 0 linhas.
SELECT data_venda, loja_id, produto_id, cliente_id, quantidade, COUNT(*) AS repeticoes
FROM vendas
GROUP BY data_venda, loja_id, produto_id, cliente_id, quantidade
HAVING COUNT(*) > 1;


-- A10. Margem de catálogo: todo produto é vendido acima do custo?
--      Resultado: margem de catálogo de 42% em todos os 12 produtos.
SELECT nome, categoria, custo_unitario, preco_catalogo,
       ROUND(100 * (preco_catalogo - custo_unitario) / preco_catalogo, 1) AS margem_catalogo_pct
FROM produtos
ORDER BY margem_catalogo_pct;

-- Conclusão da auditoria: a base está íntegra (sem nulos, órfãos,
-- duplicados ou valores fora de faixa). O tratamento necessário não é
-- de LIMPEZA, e sim de REGRA DE NEGÓCIO: decidir o que conta como
-- receita, como aplicar o desconto e como estimar o custo.


-- =====================================================================
-- PARTE B - TRATAMENTO: CAMADA ANALÍTICA (VIEW)
-- =====================================================================
-- Regras de negócio adotadas:
--   R1. receita_bruta   = quantidade * preco_unitario
--   R2. valor_desconto  = receita_bruta * desconto_percentual / 100
--   R3. receita_liquida = receita_bruta - valor_desconto
--   R4. custo_total     = quantidade * custo_unitario  (custo do cadastro)
--   R5. margem_bruta    = receita_liquida - custo_total  ("estimada",
--                         pois não há frete, imposto nem comissão)
--   R6. Só status 'Concluída' é receita. 'Cancelada' e 'Devolvida' são
--       mantidas na VIEW (flag venda_concluida = 0) porque alimentam o
--       KPI de perda. Apagar essas linhas esconderia o problema.
--   R7. mes_referencia em 'AAAA-MM' para agrupar a série temporal.
--
-- Por que VIEW: a regra fica escrita num lugar só. Se a diretoria mudar
-- a definição de receita, muda-se a VIEW e os 5 KPIs acompanham.
-- =====================================================================
CREATE OR REPLACE VIEW vw_vendas_tratadas AS
SELECT
  v.id                                         AS venda_id,
  v.data_venda,
  DATE_FORMAT(v.data_venda, '%Y-%m')           AS mes_referencia,
  l.id                                         AS loja_id,
  l.nome                                       AS loja,
  l.cidade                                     AS cidade_loja,
  p.id                                         AS produto_id,
  p.nome                                       AS produto,
  p.categoria,
  c.id                                         AS cliente_id,
  c.segmento,
  c.cidade                                     AS cidade_cliente,
  v.quantidade,
  v.preco_unitario,
  v.desconto_percentual,
  v.status,
  CASE WHEN v.status = 'Concluída' THEN 1 ELSE 0 END                         AS venda_concluida,
  ROUND(v.quantidade * v.preco_unitario, 2)                                  AS receita_bruta,
  ROUND(v.quantidade * v.preco_unitario * v.desconto_percentual / 100, 2)    AS valor_desconto,
  ROUND(v.quantidade * v.preco_unitario * (1 - v.desconto_percentual / 100), 2) AS receita_liquida,
  ROUND(v.quantidade * p.custo_unitario, 2)                                  AS custo_total,
  ROUND(v.quantidade * v.preco_unitario * (1 - v.desconto_percentual / 100)
        - v.quantidade * p.custo_unitario, 2)                                AS margem_bruta
FROM vendas v
INNER JOIN lojas    l ON l.id = v.loja_id
INNER JOIN produtos p ON p.id = v.produto_id
INNER JOIN clientes c ON c.id = v.cliente_id;


-- =====================================================================
-- PARTE C - CONCILIAÇÃO (a VIEW não perdeu nem inventou linhas)
-- =====================================================================
-- Resultado: 360 | 360 | 323 | 53938.00 | 53938.00
SELECT
  (SELECT COUNT(*) FROM vendas)                                    AS linhas_tabela,
  (SELECT COUNT(*) FROM vw_vendas_tratadas)                        AS linhas_view,
  (SELECT SUM(venda_concluida) FROM vw_vendas_tratadas)            AS vendas_concluidas,
  (SELECT SUM(quantidade * preco_unitario) FROM vendas WHERE status = 'Concluída')             AS bruto_tabela,
  (SELECT SUM(receita_bruta) FROM vw_vendas_tratadas WHERE venda_concluida = 1)                AS bruto_view;

-- Amostra da camada tratada
SELECT venda_id, data_venda, loja, produto, categoria, segmento, quantidade,
       desconto_percentual, status, receita_bruta, valor_desconto,
       receita_liquida, custo_total, margem_bruta
FROM vw_vendas_tratadas
ORDER BY venda_id
LIMIT 10;
