#!/usr/bin/env bash
# Recria o banco, aplica o tratamento e exporta os KPIs para dashboard/dados.js.
# Uso: MYSQL="mysql -u root -p" ./scripts/gerar_dashboard.sh
set -euo pipefail

cd "$(dirname "$0")/.."
MYSQL=${MYSQL:-mysql -u root}

$MYSQL < sql/01_base_retail_analytics.sql > /dev/null
$MYSQL < sql/02_tratamento_dos_dados.sql > /dev/null
json=$($MYSQL --batch --raw --skip-column-names < sql/04_dados_dashboard.sql)

[ -n "$json" ] || { echo "consulta 04 não retornou dados" >&2; exit 1; }

{
  echo "// Gerado por scripts/gerar_dashboard.sh a partir de sql/04_dados_dashboard.sql. Não editar à mão."
  echo "window.DADOS = $json;"
} > dashboard/dados.js

echo "dashboard/dados.js atualizado"
