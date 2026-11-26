FROM alpine:latest

RUN apk add --no-cache bash busybox-extras iproute2 tcpdump
