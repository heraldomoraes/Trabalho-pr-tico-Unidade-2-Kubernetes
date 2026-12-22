#!/usr/bin/env bash
set -euo pipefail
kubectl -n jogo top pods
kubectl -n jogo get hpa
kubectl -n jogo exec deploy/frontend -- sh -c '
  for i in 1 2 3; do
    (end=$(($(date +%s)+90))
     while [ "$(date +%s)" -lt "$end" ]; do
       wget -T 3 -qO /dev/null http://127.0.0.1/api/health || sleep 1
       sleep 0.02
     done) &
  done
  wait' &
pid=$!
for i in {1..13}; do
  sleep 15
  kubectl -n jogo get hpa
  kubectl -n jogo top pods || true
done
wait "$pid"
kubectl -n jogo describe hpa backend
