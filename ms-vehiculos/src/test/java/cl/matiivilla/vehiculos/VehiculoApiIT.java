package cl.matiivilla.vehiculos;

import cl.matiivilla.vehiculos.dto.VehiculoRequest;
import cl.matiivilla.vehiculos.dto.VehiculoResponse;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.test.context.ActiveProfiles;

import java.time.Year;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Prueba de integracion: levanta la aplicacion completa (web + JPA + validacion + actuator)
 * sobre una base H2 en memoria y la ejercita por HTTP, como lo haria un cliente real.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
class VehiculoApiIT {

    private static final String URL = "/api/v1/vehiculos";

    @Autowired
    private TestRestTemplate rest;

    @Test
    void crudCompleto_persisteYConsultaEnLaBaseDeDatos() {
        ResponseEntity<VehiculoResponse> creado =
                rest.postForEntity(URL, request("ITC001", "Rojo"), VehiculoResponse.class);
        assertThat(creado.getStatusCode()).isEqualTo(HttpStatus.CREATED);
        assertThat(creado.getBody()).isNotNull();
        Long id = creado.getBody().getId();
        assertThat(id).isNotNull();

        ResponseEntity<VehiculoResponse> encontrado = rest.getForEntity(URL + "/" + id, VehiculoResponse.class);
        assertThat(encontrado.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(encontrado.getBody()).isNotNull();
        assertThat(encontrado.getBody().getPatente()).isEqualTo("ITC001");

        ResponseEntity<VehiculoResponse> actualizado = rest.exchange(URL + "/" + id, HttpMethod.PUT,
                new HttpEntity<>(request("ITC001", "Azul")), VehiculoResponse.class);
        assertThat(actualizado.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(actualizado.getBody()).isNotNull();
        assertThat(actualizado.getBody().getColor()).isEqualTo("Azul");

        ResponseEntity<Void> eliminado = rest.exchange(URL + "/" + id, HttpMethod.DELETE, null, Void.class);
        assertThat(eliminado.getStatusCode()).isEqualTo(HttpStatus.NO_CONTENT);

        assertThat(rest.getForEntity(URL + "/" + id, String.class).getStatusCode())
                .isEqualTo(HttpStatus.NOT_FOUND);
    }

    @Test
    void listar_conFiltroDisponible_devuelveSoloLosVehiculosDisponibles() {
        rest.postForEntity(URL, request("ITF001", "Blanco"), VehiculoResponse.class);
        VehiculoRequest noDisponible = request("ITF002", "Negro");
        noDisponible.setDisponible(false);
        rest.postForEntity(URL, noDisponible, VehiculoResponse.class);

        ResponseEntity<VehiculoResponse[]> disponibles =
                rest.getForEntity(URL + "?disponible=true", VehiculoResponse[].class);

        assertThat(disponibles.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(disponibles.getBody()).isNotNull()
                .allMatch(VehiculoResponse::getDisponible)
                .extracting(VehiculoResponse::getPatente)
                .contains("ITF001")
                .doesNotContain("ITF002");
    }

    @Test
    void crear_conPatenteDuplicada_devuelve409() {
        rest.postForEntity(URL, request("ITD001", "Gris"), VehiculoResponse.class);

        ResponseEntity<String> duplicado = rest.postForEntity(URL, request("ITD001", "Negro"), String.class);

        assertThat(duplicado.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
    }

    @Test
    void crear_conDatosInvalidos_devuelve400() {
        ResponseEntity<String> respuesta = rest.postForEntity(URL, new VehiculoRequest(), String.class);

        assertThat(respuesta.getStatusCode()).isEqualTo(HttpStatus.BAD_REQUEST);
    }

    @Test
    void crear_conAnioFuturo_devuelve400YNoLoGuarda() {
        VehiculoRequest futuro = request("ITY001", "Gris");
        futuro.setAnio(Year.now().getValue() + 2);

        ResponseEntity<String> respuesta = rest.postForEntity(URL, futuro, String.class);
        ResponseEntity<String> listado = rest.getForEntity(URL, String.class);

        assertThat(respuesta.getStatusCode()).isEqualTo(HttpStatus.BAD_REQUEST);
        assertThat(listado.getBody()).doesNotContain("ITY001");
    }

    @Test
    void healthReadiness_incluyeLaBaseDeDatos_yEstaUp() {
        ResponseEntity<String> health = rest.getForEntity("/actuator/health/readiness", String.class);

        assertThat(health.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(health.getBody()).contains("\"status\":\"UP\"");
    }

    private static VehiculoRequest request(String patente, String color) {
        VehiculoRequest request = new VehiculoRequest();
        request.setPatente(patente);
        request.setMarca("Toyota");
        request.setModelo("Yaris");
        request.setAnio(2022);
        request.setColor(color);
        request.setTipo("Sedan");
        request.setDisponible(true);
        return request;
    }
}
