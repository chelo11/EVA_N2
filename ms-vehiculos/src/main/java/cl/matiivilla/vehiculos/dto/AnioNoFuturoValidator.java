package cl.matiivilla.vehiculos.dto;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

import java.time.Clock;
import java.time.Year;

/**
 * Valida {@link AnioNoFuturo}: acepta hasta el año siguiente al actual.
 * El reloj se inyecta solo en las pruebas, para fijar el "año actual".
 */
public class AnioNoFuturoValidator implements ConstraintValidator<AnioNoFuturo, Integer> {

    private final Clock clock;

    public AnioNoFuturoValidator() {
        this(Clock.systemDefaultZone());
    }

    AnioNoFuturoValidator(Clock clock) {
        this.clock = clock;
    }

    @Override
    public boolean isValid(Integer anio, ConstraintValidatorContext context) {
        return anio == null || anio <= Year.now(clock).getValue() + 1;
    }
}
