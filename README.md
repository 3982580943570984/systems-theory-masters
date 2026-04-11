# Лабораторные работы по оптимизации функции Schwefel

Одностраничное web-приложение для трёх лабораторных работ по дисциплине
«Теория систем и системный анализ»:

- Генетический алгоритм
- Метод роя частиц
- Параллельная имитация отжига в виде многозапусковой аппроксимации

Целевая функция фиксирована: функция Швефеля двух переменных на области `[-500, 500]`.

## Запуск

```bash
docker compose up --build
```

После запуска приложение доступно по адресу `http://localhost:8080`.

## Сервисы

- `frontend`: Vanilla TypeScript + Vite + Plotly.js, отдаётся через Nginx
- `backend`: Julia + HTTP.jl + JSON3.jl

## API

- `GET /api/health`
- `GET /api/meta`
- `POST /api/optimize`

Пример запроса:

```json
{
  "algorithm": "ga",
  "seed": 42,
  "params": {
    "populationSize": 80,
    "generations": 120,
    "crossoverRate": 0.85,
    "mutationRate": 0.15
  }
}
```
