# Trabalho prático Unidade 2 Kubernetes

**Aluno:** Heraldo Moraes • PUC Minas

Migração do [Guess Game da Unidade I](https://github.com/heraldomoraes/guess-game-docker/tree/8f058f0) para K3D. Um jogador define a palavra e compartilha o identificador da partida. Outro envia palpites e recebe dicas sobre as letras. Use apenas palavras fictícias. O jogo armazena a palavra em Base64.

**Estado da validação local:** o frontend e o backend usam imagens importadas do arquivo `apps.tar` (fora do Git). A publicação no Docker Hub do aluno está pendente. Para repetir o teste local sem compilação, copie `C:\Users\HeraldoMoraes\u2-tools\apps.tar` do ProBook para a raiz do projeto na OVA. O PostgreSQL usa a [imagem oficial](https://hub.docker.com/_/postgres), baseada no [PostgreSQL](https://www.postgresql.org/about/licence/).

## Instalação com Helm

Use a OVA da disciplina ou Linux amd64 com Docker ativo, k3d 5.8.3, kubectl compatível com Kubernetes 1.31, Helm 3.18.6, Git e acesso à internet. Para os testes, use Bash, curl e sed. Execute os comandos na raiz desta cópia. Reserve as portas locais 16443 e 18082. Escolha um nome de cluster livre e mantenha os comandos na mesma sessão.

```bash
k3d cluster list
k3d cluster create heraldo-u2-gg --api-port 127.0.0.1:16443 \
  --image rancher/k3s:v1.31.5-k3s1 --k3s-arg '--disable=traefik@server:0' \
  --kubeconfig-update-default=false --kubeconfig-switch-context=false --wait --timeout 5m
export KUBECONFIG="$(k3d kubeconfig write heraldo-u2-gg)"
kubectl get nodes
kubectl -n kube-system rollout status deployment/metrics-server --timeout=5m
docker cp apps.tar k3d-heraldo-u2-gg-server-0:/tmp/apps.tar
docker exec k3d-heraldo-u2-gg-server-0 ctr -n k8s.io images import /tmp/apps.tar
helm lint ./k8s
helm template jogo ./k8s | grep '^kind:'
helm upgrade --install jogo ./k8s -n jogo --create-namespace --wait --timeout 10m
kubectl -n jogo get pods,svc,pvc,hpa
kubectl -n jogo port-forward service/frontend 18082:80
```

Mantenha o processo aberto e visite [http://127.0.0.1:18082](http://127.0.0.1:18082). No segundo terminal, na mesma pasta, selecione o cluster novamente.

```bash
export KUBECONFIG="$(k3d kubeconfig write heraldo-u2-gg)"
kubectl -n jogo top pods
bash k8s/teste.sh
bash k8s/teste.sh --persistencia
kubectl -n jogo wait --for=jsonpath='{.status.currentReplicas}'=1 hpa/backend --timeout=5m
bash k8s/carga.sh
```

Confira as [evidências de execução](k8s/evidencias/). O primeiro teste exige HTML, prontidão, palpite incorreto e acerto. O segundo interrompe brevemente **apenas o banco do laboratório** e exige novo acerto na mesma partida após a troca do pod. A carga usa três clientes por 90 segundos no NGINX e acompanha o HPA a cada 15 segundos. Aguarde a primeira coleta se aparecer `<unknown>`. Confira os eventos SuccessfulRescale com `kubectl -n jogo describe hpa backend`. A redução depende de cair a média de CPU e expirar a janela de estabilização de 60 segundos.

## Componentes

- **Frontend** — React compilado com Node 18 e servido por NGINX na porta 80. A rota `/api/` remove o prefixo e encaminha ao Service backend:5000 por DNS do cluster. O restante usa fallback para index.html. Nenhum Ingress é necessário.
- **Backend** — Flask em Python 3.12 com Gunicorn. Um init container espera o PostgreSQL. A rota /health verifica o processo e a nova /ready executa SELECT 1. Retiramos a impressão da configuração para evitar expor credenciais. A lógica do jogo e o React foram preservados.
- **Banco** — PostgreSQL 16 Alpine, Service db:5432, uma réplica com estratégia Recreate, PVC ReadWriteOnce de 1 GiB pelo provisionador local-path do K3s e pg_isready. O volume sobrevive à substituição do pod. O Secret guess-db recebe senha aleatória durante a instalação e é reutilizado nos upgrades. Não edite nem exclua o Secret isoladamente.
- **K3s** — CoreDNS resolve os nomes dos três Services ClusterIP. O metrics-server fornece CPU ao HPA autoscaling/v2. Os três Deployments têm sondas de inicialização, prontidão e vida, além de reservas e limites de CPU e memória.

## Ajustes e manutenção

Uma instalação por namespace, pois os nomes são fixos. Em [values.yaml](k8s/values.yaml), `images` define as referências completas, `pullPolicy` controla a obtenção das imagens, `storage` define o tamanho inicial e `resources` dimensiona cada componente. O HPA usa `hpa.min` (1), `hpa.max` (4) e `hpa.cpu` (60% dos 50m solicitados por pod, ou 30m). Para atualizar, altere as tags para versões já publicadas e repita o comando helm upgrade --install. Mantenha a versão principal do PostgreSQL salvo migração planejada.

Para encerrar o acesso, pressione Ctrl+C no port-forward. Para pausar, use `k3d cluster stop heraldo-u2-gg` e retome com `k3d cluster start heraldo-u2-gg`. Para descartar definitivamente o laboratório e suas partidas, execute somente `k3d cluster delete heraldo-u2-gg`.

## Resultados locais

No ProBook, o release jogo passou pelo Helm e a entrada HTTP na porta 18082 retornou 200. A partida FGV1zEMJ continuou acessível após a troca do pod db. Após a estabilização inicial, o teste de 90 segundos mostrou a sequência 1 → 3 → 4 → 2 → 1 réplicas, com até 196% da CPU solicitada. Os avisos de falta de métricas no começo são anteriores à primeira amostra de CPU.

- [Versões, instalação e recursos](k8s/evidencias/ambiente.txt) — a última linha é o SHA-256 de apps.tar.
- [Partida e PVC antes e depois](k8s/evidencias/partida.txt)
- [Amostras de CPU, réplicas e eventos](k8s/evidencias/hpa.txt)

O ensaio usou PowerShell e Git Bash com a API do cluster em 127.0.0.1:32768. O roteiro da OVA fixa 16443 para evitar a correção manual da porta dinâmica. A execução na OVA e o download público das imagens da aplicação ainda não foram validados.
