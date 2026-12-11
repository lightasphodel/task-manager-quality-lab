# Черновик протокола выполнения (Приложение Б)

| Поле | Результат |
| --- | --- |
| Дата / рабочая станция | 2026-12-11 / LENUSIK |
| Версия Java | java version "25.0.2" 2026-01-20 LTS | Java(TM) SE Runtime Environment (build 25.0.2+10-LTS-69) | Java HotSpot(TM) 64-Bit Server VM (build 25.0.2+10-LTS-69, mixed mode, sharing) |
| Версия Maven | Apache Maven 3.9.12 (848fbb4bf2d427b72bdb2471c22fced7ebd9a7a1) | Maven home: D:\maven\apache-maven-3.9.12-bin\apache-maven-3.9.12 | Java version: 25.0.2, vendor: Oracle Corporation, runtime: C:\Program Files\Java\jdk-25.0.2 |
| Исходная ветка / Git commit | main / 99b922d |
| Нарушения Checkstyle (до / после) | 1 / 0 |
| Замечания PMD (до / после) | 4 / 0 |
| Замечания SpotBugs (до / после) | 1 / 0 |
| Найденные правила (до) | MissingJavadocType (TaskPriorityParser.java:7); UseLocaleWithCaseConversions (TaskPriorityParser.java:12); EmptyCatchBlock (TaskPriorityParser.java:13); UseEqualsToCompareStrings (TaskService.java:35); SystemPrintln (TaskService.java:39); ES_COMPARING_PARAMETER_STRING_WITH_EQ Type (TaskService:35) |
| Unit tests до исправлений (всего / неуспешных) | 11 / 2 |
| Падающие тесты до исправлений | TaskPriorityParserTest.wrapsOriginalParsingExceptionAsCause: AssertionFailedError Expected by.edu.example.taskmanager.exception.InvalidTaskPriorityException to be thrown, but nothing was thrown.; TaskServiceTest.createRejectsNullOrBlankTitle: AssertionFailedError Unexpected exception type thrown, expected: <by.edu.example.taskmanager.exception.InvalidTaskDataException> but was: <java.lang.NullPointerException> |
| Unit tests после (успешных / неуспешных) | 13 / 0 |
| Integration tests после (успешных / неуспешных) | 5 / 0 |
| Локальный quality gate | BUILD SUCCESS |
