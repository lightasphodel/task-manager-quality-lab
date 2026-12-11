# Результаты: этап before

- Дата: 2026-12-11 21:10
- Компьютер: LENUSIK
- Git: ветка main, commit 99b922d
- Java: java version "25.0.2" 2026-01-20 LTS | Java(TM) SE Runtime Environment (build 25.0.2+10-LTS-69) | Java HotSpot(TM) 64-Bit Server VM (build 25.0.2+10-LTS-69, mixed mode, sharing)
- Maven: Apache Maven 3.9.12 (848fbb4bf2d427b72bdb2471c22fced7ebd9a7a1) | Maven home: D:\maven\apache-maven-3.9.12-bin\apache-maven-3.9.12 | Java version: 25.0.2, vendor: Oracle Corporation, runtime: C:\Program Files\Java\jdk-25.0.2
- mvn clean test: код 1; анализ: код 0

### Модульные тесты (mvn clean test)

Всего: 11, падений (failures): 2, ошибок (errors): 0, пропущено: 0
- TaskPriorityParserTest.wrapsOriginalParsingExceptionAsCause: AssertionFailedError Expected by.edu.example.taskmanager.exception.InvalidTaskPriorityException to be thrown, but nothing was thrown.
- TaskServiceTest.createRejectsNullOrBlankTitle: AssertionFailedError Unexpected exception type thrown, expected: <by.edu.example.taskmanager.exception.InvalidTaskDataException> but was: <java.lang.NullPointerException>

### checkstyle - замечаний: 1

| Правило | Файл | Строка | Сообщение |
| --- | --- | --- | --- |
| MissingJavadocType | TaskPriorityParser.java | 7 | Пропущен Javadoc комментарий для 'TaskPriorityParser'. |

### pmd - замечаний: 4

| Правило | Файл | Строка | Сообщение |
| --- | --- | --- | --- |
| UseLocaleWithCaseConversions | TaskPriorityParser.java | 12 | When doing a String.toLowerCase()/toUpperCase() call, use a Locale |
| EmptyCatchBlock | TaskPriorityParser.java | 13 | Avoid empty catch blocks |
| UseEqualsToCompareStrings | TaskService.java | 35 | Use equals() to compare strings instead of '==' or '!=' |
| SystemPrintln | TaskService.java | 39 | Usage of System.out/err |

### spotbugs - замечаний: 1

| Правило | Файл | Строка | Сообщение |
| --- | --- | --- | --- |
| ES_COMPARING_PARAMETER_STRING_WITH_EQ Type | TaskService | 35 | category=BAD_PRACTICE, priority=1 |
