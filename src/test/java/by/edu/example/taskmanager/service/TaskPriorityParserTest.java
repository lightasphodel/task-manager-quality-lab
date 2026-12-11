package by.edu.example.taskmanager.service;

import by.edu.example.taskmanager.exception.InvalidTaskPriorityException;
import by.edu.example.taskmanager.model.TaskPriority;
import org.junit.jupiter.api.Test;

import java.util.Locale;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Проверки разбора параметра приоритета и сохранения причины исключения. */
class TaskPriorityParserTest {

    private final TaskPriorityParser parser = new TaskPriorityParser();

    @Test
    void parsesCaseInsensitivePriority() {
        assertEquals(TaskPriority.HIGH, parser.parse(" high "));
    }

    @Test
    void returnsNullWhenParameterIsAbsent() {
        assertNull(parser.parse(null));
    }

    @Test
    void wrapsOriginalParsingExceptionAsCause() {
        InvalidTaskPriorityException exception = assertThrows(
                InvalidTaskPriorityException.class,
                () -> parser.parse("URGENT"));
        assertNotNull(exception.getCause());
        assertEquals(IllegalArgumentException.class, exception.getCause().getClass());
        assertEquals("URGENT", exception.getSuppliedValue());
    }

    @Test
    void causeIsOriginalIllegalArgumentException() {
        InvalidTaskPriorityException exception = assertThrows(
                InvalidTaskPriorityException.class,
                () -> parser.parse("urgent"));
        assertTrue(exception.getCause() instanceof IllegalArgumentException);
    }

    @Test
    void parsesPriorityIndependentlyOfDefaultLocale() {
        // В турецкой локали "i".toUpperCase() даёт "İ", поэтому без Locale.ROOT "high" не разобрался бы.
        Locale original = Locale.getDefault();
        try {
            Locale.setDefault(Locale.forLanguageTag("tr-TR"));
            assertEquals(TaskPriority.HIGH, parser.parse("high"));
        } finally {
            Locale.setDefault(original);
        }
    }
}
