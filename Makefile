
CLUSTER_NAME ?= mini-nortelog
MANIFESTS_DIR ?= k8s
NAMESPACE ?= mini-nortelog

NODES := k3d-$(CLUSTER_NAME)-server-0 \
         k3d-$(CLUSTER_NAME)-agent-0 \
         k3d-$(CLUSTER_NAME)-agent-1

.PHONY: cluster secret deploy test images stop start destroy

cluster:
	k3d cluster create --config k3d/cluster.yaml

secret:
	@test -f .env || (echo "ERROR: No existe el archivo .env"; exit 1)
	kubectl apply -f $(MANIFESTS_DIR)/namespace.yaml
	kubectl create secret generic postgres-credentials \
		--namespace $(NAMESPACE) \
		--from-env-file=.env \
		--dry-run=client -o yaml | kubectl apply -f -
	kubectl label secret postgres-credentials \
		--namespace $(NAMESPACE) \
		app=postgres part-of=mini-nortelog --overwrite
deploy:
	kubectl apply -k $(MANIFESTS_DIR)/
	kubectl rollout status deployment/postgres -n $(NAMESPACE) --timeout=180s
	kubectl rollout status deployment/adminer -n $(NAMESPACE) --timeout=180s
	kubectl rollout status deployment/web -n $(NAMESPACE) --timeout=180s
	kubectl rollout status deployment/envios -n $(NAMESPACE) --timeout=180s

test:
	kubectl get pods -n $(NAMESPACE)
	kubectl get svc -n $(NAMESPACE)
	kubectl get ingress -n $(NAMESPACE)
	curl -fsS -H "Host: web.nortelog.localhost" http://localhost:8082/
	curl -fsS -H "Host: envios.nortelog.localhost" http://localhost:8082/
	curl -fsS -H "Host: adminer.nortelog.localhost" http://localhost:8082/

images:
	docker pull postgres:16.16
	docker pull adminer:6.3.2
	docker pull nginx:1.28.0
	docker pull traefik/whoami:v1.11.0
	@set -e; \
	for image in postgres:16.16 adminer:6.3.2 nginx:1.28.0 traefik/whoami:v1.11.0; do \
		archive=$$(echo "$$image" | tr '/:' '__').tar; \
		docker save -o "/tmp/$$archive" "$$image"; \
		for node in $(NODES); do \
			docker cp "/tmp/$$archive" "$$node:/tmp/$$archive"; \
			docker exec "$$node" ctr -n k8s.io images import "/tmp/$$archive"; \
			docker exec "$$node" rm -f "/tmp/$$archive"; \
		done; \
		rm -f "/tmp/$$archive"; \
	done
stop:
	docker stop $(NODES)

start:
	docker start $(NODES)

destroy:
	@echo "ATENCIÓN: eliminar el clúster puede provocar la pérdida de los datos de PostgreSQL."
	@read -p "Escribe ELIMINAR para confirmar: " confirm; \
	if [ "$$confirm" = "ELIMINAR" ]; then \
		k3d cluster delete $(CLUSTER_NAME); \
	else \
		echo "Operación cancelada."; \
	fi
