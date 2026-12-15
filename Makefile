.PHONY: help \
	backend-setup backend-run backend-test backend-migrate backend-check backend-sync-providers backend-shell \
	frontend-deps frontend-run frontend-web frontend-analyze frontend-test frontend-build-web \
	docker-up docker-down docker-logs

help:
	@echo "backend: setup run test migrate check sync-providers shell"
	@echo "frontend: deps run web analyze test build-web"
	@echo "docker: docker-up docker-down docker-logs"

backend-setup:
	cd backend && python3 -m venv venv && venv/bin/pip install -r requirements.txt && venv/bin/python manage.py migrate && venv/bin/python manage.py sync_providers || true

backend-run:
	cd backend && venv/bin/python manage.py runserver

backend-test:
	cd backend && venv/bin/python manage.py test apps

backend-migrate:
	cd backend && venv/bin/python manage.py makemigrations && venv/bin/python manage.py migrate && venv/bin/python manage.py sync_providers

backend-check:
	cd backend && venv/bin/python manage.py check

backend-sync-providers:
	cd backend && venv/bin/python manage.py sync_providers

backend-shell:
	cd backend && venv/bin/python manage.py shell

frontend-deps:
	cd frontend && flutter pub get

frontend-run:
	cd frontend && flutter run --dart-define=API_BASE_URL=http://localhost:8000

frontend-web:
	cd frontend && flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000

frontend-analyze:
	cd frontend && flutter analyze

frontend-test:
	cd frontend && flutter test

frontend-build-web:
	cd frontend && flutter build web --release --dart-define=API_BASE_URL=http://localhost:8000

docker-up:
	docker compose up --build

docker-down:
	docker compose down -v

docker-logs:
	docker compose logs -f
