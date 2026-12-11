# Логирование: часть all

## JUL

Вывод сохранён в lab-evidence/jul-output.txt; уровни: INFO, WARNING, SEVERE.

## REST API и MDC

| Проверка | Результат |
| --- | --- |
| POST с кириллицей | id=1, title=Проверка качества, priority=HIGH |
| X-Request-Id в ответе | 019e4ebe |
| GET ?priority=URGENT, X-Request-Id=demo-req-400 | HTTP 400 |
| GET /api/tasks/999999 | HTTP 404 |
| X-Request-Id следующего запроса | 82cf9fa4 |
| Записей с requestId=demo-req-400 | 4 |
| requestId следующих записей журнала | 21c93a42 |
| demo-req-400 не переходит в следующие запросы (MDC очищен) | True |

Журнал: logs/task-manager.log (копия lab-evidence/task-manager.log.txt).

## Ротация журнала

Параметры: LOG_DIR=logs-lab, LOG_MAX_FILE_SIZE=10KB, APP_LOG_LEVEL=DEBUG; отправлено запросов: 300.
Архивов .gz: 8
- logs-lab/archive/task-manager.2026-12-11.0.log.gz  1525 bytes
- logs-lab/archive/task-manager.2026-12-11.1.log.gz  989 bytes
- logs-lab/archive/task-manager.2026-12-11.2.log.gz  997 bytes
- logs-lab/archive/task-manager.2026-12-11.3.log.gz  1010 bytes
- logs-lab/archive/task-manager.2026-12-11.4.log.gz  971 bytes
- logs-lab/archive/task-manager.2026-12-11.5.log.gz  993 bytes
- logs-lab/archive/task-manager.2026-12-11.6.log.gz  974 bytes
- logs-lab/archive/task-manager.2026-12-11.7.log.gz  1005 bytes

