all: build-host build-router

build-host:
	docker build --platform linux/amd64 -t host_kzegani -f kzegani-host.Dockerfile .
build-router:
	docker build --platform linux/amd64 -t router_kzegani -f kzegani-router.Dockerfile .

clean:
	docker rm -f $$(docker ps -aq --filter ancestor=host_kzegani) 2>/dev/null || true
	docker rm -f $$(docker ps -aq --filter ancestor=router_kzegani) 2>/dev/null || true
	docker rmi -f host_kzegani router_kzegani 2>/dev/null || true

shell-host:
	docker exec -it $$(docker ps -qf "name=GNS3.host_kzegani") /bin/bash

shell-router:
	docker exec -it $$(docker ps -qf "name=GNS3.router_kzegani") /bin/bash
