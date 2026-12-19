LOGIN   = mbelkass
DATA    = /home/$(LOGIN)/data
COMPOSE = docker compose -f srcs/docker-compose.yml

all: up

up:
	mkdir -p $(DATA)/mariadb $(DATA)/wordpress
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

stop:
	$(COMPOSE) stop

start:
	$(COMPOSE) start

logs:
	$(COMPOSE) logs -f

ps:
	$(COMPOSE) ps

clean:
	$(COMPOSE) down -v --rmi all

fclean: clean
	sudo rm -rf $(DATA)

re: fclean all

.PHONY: all up down stop start logs ps clean fclean re