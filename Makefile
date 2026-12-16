CLUSTER  := mini-nortelog
NS       := mini-nortelog
PLATFORM := linux/$(shell uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
IMAGES   := $(shell grep -rhE '^\s+image:' k8s | awk '{print $$2}' | sort -u)

.DEFAULT_GOAL := help
.PHONY: help cluster secret deploy test images stop start destroy

help:
	@echo "Objetivos: cluster secret deploy test images stop start destroy"

cluster:
	k3d cluster create --config k3d/cluster.yaml

secret:
	@test -f .env || { echo "Falta .env: ejecuta cp .env.example .env"; exit 1; }
	kubectl apply -f k8s/namespace.yaml
	kubectl -n $(NS) create secret generic postgres-credentials --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
	kubectl -n $(NS) label secret postgres-credentials app=postgres part-of=mini-nortelog --overwrite

deploy:
	kubectl apply -k k8s
	@for d in web envios postgres adminer; do kubectl -n $(NS) rollout status deploy/$$d --timeout=180s || exit 1; done

test:
	@for h in web envios adminer; do ok=0; for i in $$(seq 1 30); do code=$$(curl -s -o /dev/null -w '%{http_code}' -H "Host: $$h.nortelog.localhost" http://localhost:8080); [ "$$code" = "200" ] && ok=1 && break; sleep 2; done; echo "$$h -> $$code"; [ "$$ok" = "1" ] || exit 1; done

images:
	@tmp=$$(mktemp --suffix=.tar); for i in $(IMAGES); do docker pull --platform $(PLATFORM) $$i && docker save --platform $(PLATFORM) $$i -o $$tmp && k3d image import $$tmp -c $(CLUSTER) || { rm -f $$tmp; exit 1; }; done; rm -f $$tmp

stop:
	k3d cluster stop $(CLUSTER)

start:
	k3d cluster start $(CLUSTER)
	@until kubectl get nodes >/dev/null 2>&1; do sleep 3; done
	kubectl get nodes

destroy:
	k3d cluster delete $(CLUSTER)
