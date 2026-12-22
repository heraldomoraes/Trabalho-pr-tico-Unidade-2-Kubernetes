# Trabalho prático Unidade 2 Kubernetes

**Aluno:** Heraldo Moraes • PUC Minas

Migração do [Guess Game da Unidade I](https://github.com/heraldomoraes/guess-game-docker/tree/8f058f0) para K3D. Um jogador define a palavra e compartilha o identificador da partida. Outro envia palpites e recebe dicas sobre as letras. Use apenas palavras fictícias. O jogo armazena a palavra em Base64.

## Imagens públicas do aluno

O cluster baixa as três imagens Linux amd64 do Docker Hub. Não é preciso compilar, importar arquivos ou fazer login.

| Componente | Repositório e tag |
|---|---|
| React e NGINX | [heraldomoraes/gg-u2-frontend:2.0.0](https://hub.docker.com/r/heraldomoraes/gg-u2-frontend/tags) |
| Flask e Gunicorn | [heraldomoraes/gg-u2-backend:2.0.1](https://hub.docker.com/r/heraldomoraes/gg-u2-backend/tags) |
| PostgreSQL | [heraldomoraes/gg-u2-postgres:16-alpine-u2.1](https://hub.docker.com/r/heraldomoraes/gg-u2-postgres/tags) |

A terceira imagem é uma republicação, sem recompilação, da variante amd64 de [postgres:16-alpine](https://hub.docker.com/_/postgres), digest de origem `sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93`. Veja a [licença do PostgreSQL](https://www.postgresql.org/about/licence/) e os [fontes da imagem oficial](https://github.com/docker-library/postgres). As licenças dos componentes permanecem na imagem.

## Instalação com Helm

Use a OVA da disciplina ou Linux amd64 com Docker ativo, k3d 5.8.3, kubectl compatível com Kubernetes 1.31, Helm 3.18.6, Git e acesso à internet. Para os testes, use Bash, curl e sed. Comece em uma pasta sem outra cópia do projeto. Reserve as portas locais 16443 e 18082. Escolha um nome de cluster livre e mantenha os comandos na mesma sessão.

```bash
git clone https://github.com/heraldomoraes/Trabalho-pr-tico-Unidade-2-Kubernetes.git
cd Trabalho-pr-tico-Unidade-2-Kubernetes
k3d cluster list
k3d cluster create heraldo-u2-hub --api-port 127.0.0.1:16443 \
  --image rancher/k3s:v1.31.5-k3s1 --k3s-arg '--disable=traefik@server:0' \
  --kubeconfig-update-default=false --kubeconfig-switch-context=false --wait --timeout 5m
export KUBECONFIG="$(mktemp)"
k3d kubeconfig get heraldo-u2-hub > "$KUBECONFIG"
kubectl get nodes
kubectl -n kube-system rollout status deployment/metrics-server --timeout=5m
helm lint ./k8s
helm template jogo ./k8s | grep '^kind:'
helm upgrade --install jogo ./k8s -n jogo --create-namespace --wait --timeout 10m
kubectl -n jogo get pods,svc,pvc,hpa
kubectl -n jogo port-forward service/frontend 18082:80
```

Mantenha o processo aberto e visite [http://127.0.0.1:18082](http://127.0.0.1:18082). No segundo terminal, na mesma pasta, selecione o cluster novamente.

```bash
export KUBECONFIG="$(mktemp)"
k3d kubeconfig get heraldo-u2-hub > "$KUBECONFIG"
# Aguarde a primeira amostra e a estabilização após o início dos pods
kubectl -n jogo top pods
bash k8s/teste.sh
bash k8s/teste.sh --persistencia
# O backend pode reiniciar durante a troca do banco. Aguarde a nova coleta.
sleep 40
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

Para encerrar o acesso, pressione Ctrl+C no port-forward. Para pausar, use `k3d cluster stop heraldo-u2-hub` e retome com `k3d cluster start heraldo-u2-hub`. Para descartar definitivamente o laboratório e suas partidas, execute somente `k3d cluster delete heraldo-u2-hub`.

## Validação com o Docker Hub

No ProBook, o cluster novo heraldo-u2-hub recebeu as três imagens por download público, sem build, importação local ou imagePullSecrets. O teste usou PowerShell e Git Bash. A OVA não foi executada. A [saída do Helm, downloads, digests e partidas](k8s/evidencias/hub.txt) identifica a partida wW0oPf7G antes e depois da troca do PostgreSQL. O mesmo PVC de 1 GiB permaneceu vinculado. Durante a recuperação houve um reinício do backend e três respostas 502 transitórias antes do novo acerto. O teste tenta novamente por até 30 ciclos. O banco tem uma única réplica e não oferece alta disponibilidade.

Os arquivos ambiente.txt, partida.txt e hpa.txt documentam o primeiro ensaio local. O último hash de ambiente.txt identifica o arquivo de imagens daquele ensaio, dispensável nesta versão.

Na [segunda medição do HPA](k8s/evidencias/hpa-hub.txt), com imagens do Docker Hub, a carga de 90 segundos elevou o backend de uma para quatro réplicas. O HPA registrou 214% da CPU solicitada para um alvo de 60%. Depois da carga, voltou a uma réplica. Os avisos iniciais de métricas indisponíveis ocorreram enquanto os pods iniciavam.
