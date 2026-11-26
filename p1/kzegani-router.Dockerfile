FROM quay.io/frrouting/frr:9.1.0

RUN apk add --no-cache bash busybox-extras iproute2 tcpdump && \
    sed -i 's/bgpd=no/bgpd=yes/' /etc/frr/daemons && \
    sed -i 's/ospfd=no/ospfd=yes/' /etc/frr/daemons && \
    sed -i 's/isisd=no/isisd=yes/' /etc/frr/daemons
