all: build-host build-router

build-host:
	docker build --platform linux/amd64 -t host_kzegani -f host.Dockerfile .
build-router:
	docker build --platform linux/amd64 -t router_kzegani -f router.Dockerfile .

clean:
	docker rm -f $$(docker ps -aq --filter ancestor=host_kzegani) 2>/dev/null || true
	docker rm -f $$(docker ps -aq --filter ancestor=router_kzegani) 2>/dev/null || true
	docker rmi -f host_kzegani router_kzegani 2>/dev/null || true

HOST_CONTAINERS := $(shell docker ps -qf "name=GNS3.host_kzegani")
ROUTER_CONTAINERS := $(shell docker ps -qf "name=GNS3.router_kzegani")

FIRST_HOST  := $(word 4, $(HOST_CONTAINERS))
SECOND_HOST := $(word 3, $(HOST_CONTAINERS))
THIRD_HOST := $(word 2, $(HOST_CONTAINERS))
FORTH_HOST := $(word 1, $(HOST_CONTAINERS))

FIRST_ROUTER  := $(word 4, $(ROUTER_CONTAINERS))
SECOND_ROUTER := $(word 3, $(ROUTER_CONTAINERS))
THIRD_ROUTER := $(word 2, $(ROUTER_CONTAINERS))
FORTH_ROUTER := $(word 1, $(ROUTER_CONTAINERS))

shell-host-1:
	docker exec -it $(FIRST_HOST) /bin/bash

shell-router-1:
	docker exec -it $(FIRST_ROUTER) /bin/bash

shell-host-2:
	docker exec -it $(SECOND_HOST) /bin/bash

shell-router-2:
	docker exec -it $(SECOND_ROUTER) /bin/bash

shell-host-3:
	docker exec -it $(THIRD_HOST) /bin/bash

shell-router-3:
	docker exec -it $(THIRD_ROUTER) /bin/bash

shell-host-4:
	docker exec -it $(FORTH_HOST) /bin/bash

shell-router-4:
	docker exec -it $(FORTH_ROUTER) /bin/bash
