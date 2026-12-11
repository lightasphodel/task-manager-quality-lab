package by.edu.example.taskmanager.service;

import by.edu.example.taskmanager.exception.InvalidTaskPriorityException;
import by.edu.example.taskmanager.model.TaskPriority;
import org.springframework.stereotype.Component;

import java.util.Locale;

/**
 * Преобразует текстовый параметр запроса priority в значение {@link TaskPriority}.
 *
 * <p>Регистр и пробелы по краям не учитываются. Некорректное значение не подменяется
 * приоритетом по умолчанию: выбрасывается {@link InvalidTaskPriorityException},
 * в которой исходная {@link IllegalArgumentException} сохранена как причина (cause).</p>
 */
@Component
public class TaskPriorityParser {

    /**
     * Разбирает текстовое значение приоритета.
     *
     * @param rawValue значение параметра запроса; null означает отсутствие фильтра
     * @return приоритет или null, если параметр не передан
     * @throws InvalidTaskPriorityException если значение не соответствует ни одному приоритету
     */
    public TaskPriority parse(String rawValue) {
        if (rawValue == null) {
            return null;
        }
        try {
            // Locale.ROOT: результат не зависит от языковых настроек ОС (пример — турецкая локаль).
            return TaskPriority.valueOf(rawValue.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException cause) {
            // Перевод исключения (exception translation) с сохранением исходной причины.
            throw new InvalidTaskPriorityException(rawValue, cause);
        }
    }
}
