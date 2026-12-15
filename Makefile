COMPOSE := sudo docker compose -f srcs/docker-compose.yml
DATA_DIR := /home/rexposit/data

all: up

up:
	sudo mkdir -p $(DATA_DIR)/mariadb $(DATA_DIR)/wordpress
	$(COMPOSE) up -d --build --force-recreate

down:
	$(COMPOSE) down

.PHONY: all up down