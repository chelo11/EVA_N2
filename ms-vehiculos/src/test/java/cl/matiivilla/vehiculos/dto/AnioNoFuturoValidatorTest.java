package cl.matiivilla.vehiculos.dto;

import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;

import static org.assertj.core.api.Assertions.assertThat;

class AnioNoFuturoValidatorTest {

    // "Hoy" fijo: 10 de diciembre de 2026, así la prueba no depende de la fecha real
    private final AnioNoFuturoValidator validator = new AnioNoFuturoValidator(
            Clock.fixed(Instant.parse("2026-12-10T12:00:00Z"), ZoneOffset.UTC));

    @Test
    void anioActualYAnteriores_sonValidos() {
        assertThat(validator.isValid(2026, null)).isTrue();
        assertThat(validator.isValid(1950, null)).isTrue();
    }

    @Test
    void anioSiguiente_esValido() {
        assertThat(validator.isValid(2027, null)).isTrue();
    }

    @Test
    void anioPosteriorAlSiguiente_esInvalido() {
        assertThat(validator.isValid(2028, null)).isFalse();
        assertThat(validator.isValid(2999, null)).isFalse();
    }

    @Test
    void anioNulo_loRechazaNotNull_noEsteValidador() {
        assertThat(validator.isValid(null, null)).isTrue();
    }
}
