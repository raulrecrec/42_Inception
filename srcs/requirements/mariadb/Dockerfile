FROM	debian:bookworm

RUN	apt-get update && \
	apt-get install -y --no-install-recommends \
	mariadb-server \
	mariadb-client && \
	rm -rf /var/lib/apt/lists/*