#!/usr/bin/env bash
set -euo pipefail
base=http://127.0.0.1:18082
curl -fsS "$base/" | grep -qi '<html'
curl -fsS "$base/api/ready"
post() { curl -fsS --max-time 10 -H 'Content-Type: application/json' -d "$2" "$base/api/$1"; }
id=$(post create '{"password":"nuvem"}' | sed -nE 's/.*"game_id":[[:space:]]*"([A-Za-z0-9]+)".*/\1/p')
[[ ${#id} -eq 8 ]]
echo "Partida $id"
post "guess/$id" '{"guess":"folha"}' | grep Incorrect
post "guess/$id" '{"guess":"nuvem"}' | grep Correct
if [[ ${1:-} == --persistencia ]]; then
  kubectl -n jogo delete pod -l app=db --timeout=120s
  kubectl -n jogo rollout status deploy/db --timeout=180s
  for i in {1..30}; do
    if post "guess/$id" '{"guess":"nuvem"}' | grep Correct; then
      echo "Partida $id recuperada"
      exit 0
    fi
    sleep 3
  done
  exit 1
fi
