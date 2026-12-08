FROM	debian:bookworm

RUN	apt-get update && \
	apt-get install -y --no-install-recommends \
	mariadb-server \
	mariadb-client && \
	rm -rf /var/lib/mysql/* /var/lib/apt/lists/*

COPY	conf/99-inception.cnf /etc/mysql/mariadb.conf.d/99-inception.cnf

COPY	tools/init.sh /usr/local/bin/init.sh

RUN	chmod +x /usr/local/bin/init.sh

ENTRYPOINT	["/usr/local/bin/init.sh"]