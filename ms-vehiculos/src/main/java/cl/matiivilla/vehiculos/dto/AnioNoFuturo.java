package cl.matiivilla.vehiculos.dto;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * El año de fabricación no puede ser posterior al año siguiente al actual
 * (se aceptan los modelos del próximo año, que se venden antes de que comience).
 * Un valor nulo se considera válido: lo rechaza {@code @NotNull}.
 */
@Documented
@Constraint(validatedBy = AnioNoFuturoValidator.class)
@Target({ElementType.FIELD, ElementType.PARAMETER})
@Retention(RetentionPolicy.RUNTIME)
public @interface AnioNoFuturo {

    String message() default "El año no puede ser posterior al próximo año";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};
}
