.PHONY: cluster stop start destroy

cluster:
	k3d cluster create --config k3d/cluster.yaml
	kubectl get nodes

stop:
	k3d cluster stop mini-nortelog

start:
	k3d cluster start mini-nortelog

destroy:
	k3d cluster delete mini-nortelog
