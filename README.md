# EVA_TRANVERSAL · Ciclo DevOps del microservicio `ms-vehiculos`

[![CI/CD](https://github.com/chelo11/EVA_TRANVERSAL/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/chelo11/EVA_TRANVERSAL/actions/workflows/ci-cd.yml)
[![Quality Gate](https://sonarcloud.io/api/project_badges/measure?project=chelo11_EVA_N2&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=chelo11_EVA_N2)
[![Cobertura](https://sonarcloud.io/api/project_badges/measure?project=chelo11_EVA_N2&metric=coverage)](https://sonarcloud.io/summary/new_code?id=chelo11_EVA_N2)
[![Vulnerabilidades](https://sonarcloud.io/api/project_badges/measure?project=chelo11_EVA_N2&metric=vulnerabilities)](https://sonarcloud.io/summary/new_code?id=chelo11_EVA_N2)

**Asignatura:** DOY0101 Ingeniería DevOps · **Evaluación Final Transversal (EFT)**

**Integrantes:** Marcelo Acevedo Alarcón · Daniel Ríos Valle

Ciclo DevOps completo del microservicio de vehículos: modelo de ramas **Git Flow** con pull requests revisados, pipeline
de **GitHub Actions** con pruebas dentro del contenedor, análisis de calidad y seguridad que **detienen el pipeline**,
publicación de la imagen en **Docker Hub**, pruebas de aceptación en un Kubernetes de *staging*, despliegue continuo con
**aprobación** en **producción (k3s sobre AWS EC2)**, malla de servicios **Istio**, y monitoreo con **Prometheus,
Grafana, Kiali y AWS CloudWatch**.

> Este repositorio parte de la Evaluación Parcial N°2 (EVA_N2) y la extiende para la EFT. Las guías de trabajo del
> equipo están en [`CONTRIBUTING.md`](CONTRIBUTING.md).

---

## Índice

1. [El microservicio](#1-el-microservicio)
2. [Arquitectura](#2-arquitectura)
3. [Estructura del repositorio](#3-estructura-del-repositorio)
4. [Modelo de ramas Git Flow (IE1, IE3, IE5)](#4-modelo-de-ramas-git-flow-ie1-ie3-ie5)
5. [Pipeline CI/CD (IE4, IE9)](#5-pipeline-cicd-ie4-ie9)
6. [Contenedor e imagen (IE2, IE6)](#6-contenedor-e-imagen-ie2-ie6)
7. [Pruebas automatizadas (IE7)](#7-pruebas-automatizadas-ie7)
8. [Seguridad, cumplimiento y aprobaciones (IE8, IE9, IE13)](#8-seguridad-cumplimiento-y-aprobaciones-ie8-ie9-ie13)
9. [Escalabilidad y desempeño](#9-escalabilidad-y-desempeño)
10. [Despliegue continuo y trazabilidad (IE10)](#10-despliegue-continuo-y-trazabilidad-ie10)
11. [Kubernetes e Istio (IE10, IE12)](#11-kubernetes-e-istio-ie10-ie12)
12. [Monitoreo, logging y dashboards (IE11, IE12)](#12-monitoreo-logging-y-dashboards-ie11-ie12)
13. [Justificación técnica de las decisiones](#13-justificación-técnica-de-las-decisiones)
14. [Cómo ejecutarlo](#14-cómo-ejecutarlo)
15. [Configuración requerida](#15-configuración-requerida)
16. [Indicadores de evaluación y evidencia](#16-indicadores-de-evaluación-y-evidencia)
17. [Declaración de uso de IA](#17-declaración-de-uso-de-ia)
18. [Conclusiones y reflexiones individuales](#18-conclusiones-y-reflexiones-individuales)

---

## 1. El microservicio

API REST de vehículos (Spring Boot 3.5, Java 21, MySQL 8.4) con documentación Swagger.

| Método | Ruta | Descripción |
|---|---|---|
| `GET` | `/` | Información de la API |
| `GET` | `/api/v1/vehiculos` | Listar vehículos; con `?disponible=true` o `?disponible=false` filtra por disponibilidad (400 si el valor no es booleano) |
| `GET` | `/api/v1/vehiculos/{id}` | Buscar por id (404 si no existe) |
| `POST` | `/api/v1/vehiculos` | Crear (400 si los datos son inválidos o el año de fabricación es posterior al próximo año, 409 si la patente ya existe) |
| `PUT` | `/api/v1/vehiculos/{id}` | Actualizar |
| `DELETE` | `/api/v1/vehiculos/{id}` | Eliminar (204) |
| `GET` | `/actuator/health/liveness` · `/readiness` | Health checks que usa Kubernetes |
| `GET` | `/actuator/prometheus` | Métricas para Prometheus (Micrometer) |
| `GET` | `/swagger-ui/index.html` | Documentación interactiva |

**Producción:** `http://<IP de la EC2>/swagger-ui/index.html`

## 2. Arquitectura

```mermaid
flowchart LR
    dev([Desarrollador]) -->|feature/* · hotfix/*<br/>pull request| gh[GitHub<br/>chelo11/EVA_TRANVERSAL]
    gh --> ci

    subgraph ci [GitHub Actions]
        direction LR
        t[1 · Pruebas<br/>+ JaCoCo] --> s[2 · SonarCloud<br/>Quality Gate]
        sec[Secretos, cumplimiento,<br/>dependencias, Git Flow] --> d
        s --> d[3 · Pruebas en el contenedor<br/>imagen + Trivy + SBOM]
        d --> st[4 · Staging kind<br/>pruebas de aceptación]
        st --> ap{{Aprobación<br/>environment production}}
        ap --> pr[5 · Producción]
    end

    dep[Dependabot] -.->|PRs de actualización| gh
    s -.-> sc[(SonarCloud)]
    d -->|push tag sha / develop| hub[(Docker Hub)]
    pr -->|SSH: imagen + manifiestos| ec2
    pr -->|métricas del pipeline| cw

    subgraph ec2 [AWS EC2 · k3s · Istio ambient]
        direction TB
        tr[Traefik Ingress :80] --> svc[Service ms-vehiculos]
        svc --> p1[Pod API]
        svc --> p2[Pod API]
        hpa[HPA 2-4 réplicas] -.-> p1
        p1 -->|mTLS ztunnel| db[(MySQL<br/>StatefulSet + PVC)]
        p2 -->|mTLS ztunnel| db
        mon[Prometheus · Grafana · Kiali]
        fb[Fluent Bit + sonda]
    end

    fb -->|logs y métricas| cw[(AWS CloudWatch<br/>alarmas + dashboard)]
    user([Usuario]) -->|HTTP| tr
```

| Entorno | Dónde | Cuándo se despliega |
|---|---|---|
| Desarrollo | PC local con Docker Compose | Manualmente |
| Staging | Clúster **kind** efímero (Kubernetes v1.36) dentro del runner de GitHub | En cada PR a `develop`/`main` y en cada push a `develop`/`main` |
| Producción | **k3s v1.36** en AWS EC2 (Ubuntu, t3.medium) con Istio 1.32 en modo *ambient* | Solo desde `main`, si staging pasó y un revisor **aprueba** el despliegue |

## 3. Estructura del repositorio

```
.
├── .github/
│   ├── workflows/ci-cd.yml        # Pipeline CI/CD (Git Flow, calidad, seguridad, imagen, staging, producción)
│   ├── workflows/scorecard.yml    # Auditoría OpenSSF Scorecard de la cadena de suministro
│   ├── dependabot.yml             # Actualización automática de dependencias (PRs a develop)
│   ├── CODEOWNERS                 # Revisores obligatorios por carpeta
│   ├── pull_request_template.md   # Checklist de cada PR (tipo feature / release / hotfix)
│   └── trivy/trivyignore          # Excepciones documentadas del gate de Trivy
├── ms-vehiculos/                  # Código del microservicio
│   ├── Dockerfile                 # Multi-stage: deps → test → build → runtime (no-root)
│   ├── pom.xml                    # JaCoCo (umbral de cobertura), Failsafe, SonarCloud, parches de seguridad
│   └── src/                       # Código y pruebas (unitarias, web e integración)
├── k8s/
│   ├── base/                      # Manifiestos comunes (Deployment, StatefulSet, HPA, NetworkPolicy, ...)
│   └── overlays/
│       ├── staging/               # kind
│       └── production/            # k3s + Ingress Traefik
├── infra/
│   ├── setup-ec2.sh               # Prepara la EC2: disco, swap, k3s, namespace, Secret
│   ├── setup-observabilidad.sh    # Instala Istio, Prometheus/Grafana/Kiali y CloudWatch (idempotente)
│   └── observabilidad/
│       ├── istio/                 # Istio ambient + políticas mTLS y de autorización
│       ├── addons/                # Prometheus, Grafana (dashboard propio) y Kiali endurecidos
│       └── cloudwatch/            # Fluent Bit (logs), sonda (métricas) y dashboard de CloudWatch
├── scripts/
│   ├── render-manifests.sh        # Fija la imagen del commit y la anotación de trazabilidad
│   ├── smoke-test.sh              # Pruebas de humo y de aceptación (CRUD) contra un despliegue real
│   ├── deploy-k3s.sh              # Despliegue en la EC2 con rollback automático
│   └── tunel-observabilidad.sh    # Túnel SSH a Grafana, Kiali y Prometheus de producción
├── CONTRIBUTING.md                # Modelo de ramas, flujo de trabajo, commits, PRs y versionado
├── .gitmessage                    # Plantilla de mensaje de commit (Conventional Commits)
├── docker-compose.yml             # Entorno de desarrollo local
└── .env.example                   # Plantilla de variables locales (.env no se versiona)
```

## 4. Modelo de ramas Git Flow (IE1, IE3, IE5)

Detalle completo en [`CONTRIBUTING.md`](CONTRIBUTING.md).

```mermaid
gitGraph
    commit id: "v1.0.0" tag: "v1.0.0"
    branch develop
    checkout develop
    branch feature/filtro-vehiculos-disponibles
    checkout feature/filtro-vehiculos-disponibles
    commit id: "feat(api)"
    commit id: "test(aceptacion)"
    checkout develop
    merge feature/filtro-vehiculos-disponibles
    checkout main
    merge develop tag: "v1.1.0"
    branch hotfix/validar-anio-futuro
    checkout hotfix/validar-anio-futuro
    commit id: "fix(api)"
    checkout main
    merge hotfix/validar-anio-futuro tag: "v1.1.1"
    checkout develop
    merge main id: "back-merge"
```

| Rama | Propósito | Se crea desde | Se integra en | Despliegue |
|---|---|---|---|---|
| `main` | Código en producción; cada merge es una versión | — | — | Producción (con aprobación) |
| `develop` | Integración de funcionalidades terminadas | `main` | `main` (PR de *release*) | Staging + imagen `develop` en Docker Hub |
| `feature/<nombre>` | Una funcionalidad o mejora | `develop` | `develop` (PR) | Staging en el PR |
| `hotfix/<nombre>` | Corrección urgente de producción | `main` | `main` (PR) y luego `develop` (*back-merge*) | Producción tras el PR |

**Cómo se hace cumplir el modelo:**

| Control | Dónde | Efecto |
|---|---|---|
| Check **Git Flow - rama de origen del PR** | job `gitflow` de [`ci-cd.yml`](.github/workflows/ci-cd.yml) | Un PR a `main` solo puede venir de `develop` o `hotfix/*`; un PR a `develop` solo de `feature/*`, `hotfix/*`, `main` (*back-merge*) o Dependabot. Si no, el pipeline falla. También avisa si el título no sigue Conventional Commits |
| Ruleset de `main` y `develop` | *Settings → Rules* | Prohíbe el push directo, el *force push* y el borrado; exige PR, checks en verde y (en `main`) la aprobación de un revisor |
| `CODEOWNERS` | [`.github/CODEOWNERS`](.github/CODEOWNERS) | Asigna los revisores obligatorios de pipeline, `k8s/`, `infra/` y `scripts/` |
| Plantilla de PR | [`.github/pull_request_template.md`](.github/pull_request_template.md) | Tipo de cambio (feature / release / hotfix), cómo se probó y checklist |
| Commits documentados | [`.gitmessage`](.gitmessage) y CONTRIBUTING §3 | Conventional Commits con cuerpo que explica qué se hizo, por qué y cómo se verificó |
| Versionado | CONTRIBUTING §5 | Tags SemVer anotados en `main` (`v1.0.0`, `v1.1.0`, `v1.1.1`, `v1.2.0`) |

**Evidencia del flujo en el repositorio:**

| Flujo | Pull request | Qué muestra |
|---|---|---|
| Funcionalidad (`feature` → `develop`) | [PR de `feature/evidencia-readme`](https://github.com/chelo11/EVA_TRANVERSAL/pulls?q=is%3Apr+head%3Afeature%2Fevidencia-readme) | Corrección de esta tabla de evidencia, integrada en `develop` con el pipeline completo (Git Flow, pruebas, SonarCloud, imagen y staging) |
| Corrección urgente (`hotfix` → `main`) | [#19](https://github.com/chelo11/EVA_TRANVERSAL/pull/19) `hotfix/validar-anio-futuro` | Año de fabricación futuro rechazado con 400; prueba que reproduce el error |
| Versión a producción (`develop` → `main`) | [#21](https://github.com/chelo11/EVA_TRANVERSAL/pull/21) y [anteriores](https://github.com/chelo11/EVA_TRANVERSAL/pulls?q=is%3Apr+head%3Adevelop+base%3Amain) | *Release* con aprobación del despliegue. El #21 lleva a producción la documentación de la EFT y el check de Git Flow (`v1.2.0`) |
| *Back-merge* (`main` → `develop`) | [`f1e1249`](https://github.com/chelo11/EVA_TRANVERSAL/commit/f1e1249bbfe10cb169970b15f7d6e029279ae809) y [#17 y siguientes](https://github.com/chelo11/EVA_TRANVERSAL/pulls?q=is%3Apr+head%3Amain+base%3Adevelop) | `develop` recibe lo que entró a `main`. En `f1e1249` el conflicto del #21 se resolvió en GitHub y `develop` incorporó el hotfix (#19) y los PR #18 y #20 |
| Check de Git Flow en acción | [Ejecución del PR #20 contra `main`](https://github.com/chelo11/EVA_TRANVERSAL/actions/runs/48645007424) | El check detuvo el pipeline: *"Un PR hacia 'main' no puede venir de 'feature/documentacion-eft'"* |
| Desviaciones del modelo | [#18](https://github.com/chelo11/EVA_TRANVERSAL/pull/18) `feature/filtro-vehiculos-disponibles` y [#20](https://github.com/chelo11/EVA_TRANVERSAL/pull/20) `feature/documentacion-eft` | Ambos se integraron directamente en `main`, sin pasar por `develop`. El #18 es anterior al check de Git Flow; en el #20 el check quedó en rojo, pero no estaba entre los checks obligatorios del ruleset y GitHub permitió el merge. Por eso §15 lo incluye en los checks obligatorios de `main` |
| Actualizaciones automáticas (Dependabot → `develop`) | [#16 y otros](https://github.com/chelo11/EVA_TRANVERSAL/pulls?q=is%3Apr+author%3Aapp%2Fdependabot) | Dependencias actualizadas por PR, con el pipeline completo |
| Imagen publicada | [Docker Hub `enter11/ms-vehiculos`](https://hub.docker.com/r/enter11/ms-vehiculos) | Tags del commit, `develop` y `latest` (§6) |
| Versiones | [Tags](https://github.com/chelo11/EVA_TRANVERSAL/tags) | `v1.0.0`, `v1.1.0` (filtro), `v1.1.1` (hotfix), `v1.2.0` (documentación de la EFT y check de Git Flow) |

## 5. Pipeline CI/CD (IE4, IE9)

Archivo: [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml).

**Disparadores:**

| Evento | Qué se ejecuta |
|---|---|
| `pull_request` a `develop` o `main` | Todo hasta staging, más revisión de dependencias y Git Flow. La imagen se construye y escanea, pero no se publica |
| `push` a `develop` (merge de un PR) | Todo hasta staging; la imagen se publica en Docker Hub con el tag del commit y el tag `develop` |
| `push` a `main` (merge de una *release* o *hotfix*) | Todo, más el despliegue a producción después de la aprobación |
| `workflow_dispatch` | Ejecución manual (*Actions → CI/CD ms-vehiculos → Run workflow*), por ejemplo después de reiniciar el laboratorio |

**Jobs:**

| # | Job | Qué hace | Detiene el pipeline si... | IE |
|---|---|---|---|---|
| 1 | **Pruebas unitarias y cobertura** | `mvn verify`: pruebas unitarias y web (Surefire), pruebas de integración (Failsafe, H2) y `jacoco:check` | falla una prueba o la cobertura baja de 80 % líneas / 70 % ramas | IE7 |
| 2 | **SonarCloud** | Análisis estático: bugs, vulnerabilidades, *security hotspots*, *code smells*, duplicación, cobertura | el **Quality Gate** no se aprueba (`sonar.qualitygate.wait=true`) | IE8 |
| – | **Revisión de dependencias** (solo PR) | Compara las dependencias del PR con la base de vulnerabilidades de GitHub | el PR agrega una dependencia con vulnerabilidad **HIGH/CRITICAL** | IE8 |
| – | **Git Flow - rama de origen del PR** (solo PR) | Valida la rama de origen según el destino y la convención del título | la rama de origen no está permitida para ese destino | IE1, IE9 |
| – | **Seguridad - secretos y cumplimiento (Trivy)** | Busca secretos en todo el repositorio; audita Dockerfile y manifiestos de Kubernetes contra CIS / NSA-CISA y sube el reporte a *Security → Code scanning* | hay un secreto en el código o un hallazgo de configuración **HIGH/CRITICAL** | IE8, IE13 |
| 3 | **Imagen Docker + Trivy** | Ejecuta las pruebas **dentro del contenedor** (etapa `test`), construye la imagen final, la escanea, genera el SBOM y la **publica en Docker Hub** (solo en push) | falla una prueba en el contenedor o Trivy encuentra una vulnerabilidad **CRITICAL/HIGH con parche** | IE2, IE6, IE7 |
| 4 | **Staging (kind)** | Kubernetes efímero: valida los manifiestos de producción (*dry-run*), despliega y ejecuta las **pruebas de aceptación** CRUD contra MySQL | el rollout no termina o falla una prueba de aceptación | IE10, IE13 |
| 5 | **Producción (k3s en EC2)** — solo `main` | Espera la **aprobación** del environment `production`; copia la imagen por SSH, aplica los manifiestos, espera el *rolling update*, ejecuta pruebas de humo, marca la imagen `latest` en Docker Hub y publica las métricas del pipeline en CloudWatch | el rollout o las pruebas fallan → **rollback automático** a la revisión anterior | IE10, IE11, IE13 |

```mermaid
flowchart LR
    A[1 Pruebas] --> B[2 SonarCloud]
    R[Revisión de<br/>dependencias] --> C
    G[Git Flow] --> C
    S[Secretos y<br/>cumplimiento] --> C
    B --> C[3 Pruebas en el contenedor<br/>imagen + Trivy]
    C -->|push| H[(Docker Hub)]
    C --> D[4 Staging kind<br/>aceptación]
    D -->|solo main| AP{{Aprobación}}
    AP --> E[5 Producción k3s]
    E -->|falla| RB[Rollback automático]
```

La imagen se construye **una sola vez** (job 3) y se exporta con `docker save`; ese mismo archivo es el que se carga en
staging y en producción. Cada job escribe un resumen (pruebas, cobertura, hallazgos, imagen publicada, despliegue) en la
página de la ejecución.

## 6. Contenedor e imagen (IE2, IE6)

[`ms-vehiculos/Dockerfile`](ms-vehiculos/Dockerfile)

```
deps (JDK + dependencias Maven) ──┬──► test    (mvn verify: pruebas dentro del contenedor)
                                  └──► build   (mvn package + capas de Spring Boot) ──► runtime (JRE, no-root)
```

| Configuración | Detalle |
|---|---|
| Multi-stage | `deps`, `test` y `build` con `eclipse-temurin:21-jdk-alpine-3.24`; imagen final `runtime` con `eclipse-temurin:21-jre-alpine-3.24` (sin JDK, Maven ni código fuente) |
| Pruebas en el contenedor | El pipeline construye primero la etapa `test` (`docker build --target test`): las pruebas corren en el mismo sistema operativo y JDK de la imagen; si fallan, la imagen final no se construye |
| Capas de Spring Boot | `java -Djarmode=tools -jar application.jar extract --layers`: capas `dependencies`, `spring-boot-loader`, `snapshot-dependencies` y `application` copiadas por separado |
| Caché de dependencias | `COPY pom.xml` + `dependency:go-offline` en la etapa `deps`, antes de copiar `src/`; caché de capas de Buildx en GitHub Actions |
| Imagen base | Java 21 y Alpine 3.24 fijados por tag; Dependabot propone las actualizaciones |
| Parches del SO | `apk upgrade` en la etapa final: incorpora los parches de Alpine publicados después de la imagen base |
| Usuario | UID/GID numérico 10001 (no root) |
| JVM | `-XX:MaxRAMPercentage=60.0 -XX:+ExitOnOutOfMemoryError` |
| Otros | `HEALTHCHECK` contra `/actuator/health/liveness`; `.dockerignore` excluye `target/`, `.env`, llaves `.pem`; etiquetas OCI (`revision`, `source`, `created`) agregadas por el pipeline |

**Publicación en Docker Hub** (repositorio [`enter11/ms-vehiculos`](https://hub.docker.com/r/enter11/ms-vehiculos); el
usuario sale de la variable `DOCKERHUB_USERNAME`), solo si las pruebas y los escaneos pasaron:

| Tag | Cuándo se publica | Significado |
|---|---|---|
| `<SHA del commit>` | Cada push a `develop` o `main` | Versión inmutable y trazable al commit |
| `develop` | Cada push a `develop` | Última versión integrada |
| `latest` | Después de un despliegue exitoso a producción | Versión que está corriendo en producción |

## 7. Pruebas automatizadas (IE7)

JUnit 5, Mockito, AssertJ, MockMvc y Spring Boot Test.

| Prueba | Tipo | Dónde corre | Casos cubiertos |
|---|---|---|---|
| `VehiculoServiceTest` | Unitaria (Mockito) | Job 1 y contenedor (etapa `test`) | Listado, filtro por disponibilidad, búsqueda, creación, actualización, eliminación; **404** si no existe; **409** por patente duplicada |
| `VehiculoControllerTest` | Capa web (`@WebMvcTest`) | Job 1 y contenedor | Códigos HTTP 200/201/204/400/404/409; validación de entrada (`@Valid`), incluido el año de fabricación futuro en POST y PUT; filtro `?disponible=` y valor inválido (400) |
| `HomeControllerTest` | Capa web | Job 1 y contenedor | Respuesta del endpoint raíz |
| `AnioNoFuturoValidatorTest` | Unitaria | Job 1 y contenedor | Regla del año de fabricación con un reloj fijo: año actual y siguiente válidos, posteriores inválidos, nulo delegado a `@NotNull` |
| `VehiculoApiIT` | Integración (`@SpringBootTest`, H2) | Job 1 y contenedor | La aplicación completa por HTTP: CRUD persistido en la base de datos, filtro por disponibilidad, patente duplicada (409), datos inválidos o año futuro (400) y *readiness* con la base de datos |
| `scripts/smoke-test.sh --crud` | **Aceptación** de punta a punta | Staging (kind) | Crear → buscar → filtrar disponibles → duplicado (409) → inválido (400) → año futuro (400) → actualizar → eliminar → 404, contra MySQL real en Kubernetes |
| `scripts/smoke-test.sh` | Humo (solo lectura) | Producción, dentro de la EC2 y desde Internet | Health checks, raíz, listado, filtro, OpenAPI y métricas de Prometheus |

**Políticas de calidad** (si alguna no se cumple, el pipeline se detiene):

1. Todas las pruebas deben pasar, fuera y dentro del contenedor.
2. Cobertura mínima de 80 % de líneas y 70 % de ramas (`jacoco:check` en [`pom.xml`](ms-vehiculos/pom.xml)). Cobertura actual: 100 % de líneas y de ramas.
3. Quality Gate de SonarCloud aprobado.
4. Pruebas de aceptación de staging aprobadas antes de llegar a producción.

Los reportes de pruebas y cobertura quedan como **artefactos** de cada ejecución, y la cobertura se muestra en el
resumen del job.

## 8. Seguridad, cumplimiento y aprobaciones (IE8, IE9, IE13)

### Análisis y escaneos

| Capa | Herramienta y configuración | Dónde |
|---|---|---|
| Código | **SonarCloud** con Quality Gate bloqueante en cada PR y push | job 2 |
| Dependencias | **Dependency Review**: bloquea PRs con dependencias nuevas HIGH/CRITICAL | job `dependency-review` |
| Dependencias | **Dependabot** semanal (Maven, Dockerfile, manifiestos de Kubernetes, Docker Compose y GitHub Actions), con PRs a `develop` | [`.github/dependabot.yml`](.github/dependabot.yml) |
| Dependencias | Versiones de Tomcat y Jackson sobrescritas sobre el BOM de Spring Boot para corregir CVE CRITICAL/HIGH | [`pom.xml`](ms-vehiculos/pom.xml) |
| Secretos | **Trivy** (`scanners: secret`) sobre todo el repositorio en cada ejecución; además *Secret scanning* y *push protection* de GitHub | job `compliance` |
| Configuración | **Trivy** `config`: Dockerfile y manifiestos de Kubernetes contra controles CIS y NSA-CISA; bloquea HIGH/CRITICAL y anota el archivo y la línea | job `compliance` |
| Imagen | **Trivy** bloquea CRITICAL/HIGH con parche en la imagen de la API; reporta MySQL y busybox; genera SBOM CycloneDX | job 3 |
| Excepciones | CVE-2026-47884 y CVE-2026-47890 (Spring Framework 6.2.19, corregidas solo en 7.0.9) excluidas del gate hasta el 2027-03-31; siguen visibles en *Code scanning*. El código no usa `XsltView` ni Server-Sent Events | [`.github/trivy/trivyignore`](.github/trivy/trivyignore) |
| Cadena de suministro | Todas las GitHub Actions fijadas por **SHA de commit**; auditoría semanal **OpenSSF Scorecard** | `ci-cd.yml`, [`scorecard.yml`](.github/workflows/scorecard.yml) |

### Gates: qué detiene el pipeline

| Gate | Umbral | Consecuencia |
|---|---|---|
| Pruebas (fuera y dentro del contenedor) | Cualquier prueba fallida | No se construye ni publica la imagen |
| Cobertura (JaCoCo) | < 80 % líneas o < 70 % ramas | Falla el job 1 |
| Quality Gate de SonarCloud | No aprobado | Falla el job 2 |
| Revisión de dependencias | Dependencia nueva HIGH/CRITICAL | Falla el PR |
| Secretos | Cualquier secreto detectado | Falla el job `compliance` |
| Configuración (CIS / NSA-CISA) | Hallazgo HIGH/CRITICAL | Falla el job `compliance` |
| Imagen (Trivy) | CRITICAL/HIGH con parche disponible | No se publica en Docker Hub ni se despliega |
| Git Flow | Rama de origen no permitida | Falla el PR |
| Pruebas de aceptación | Cualquier fallo en staging | No llega a producción |
| Pruebas de humo en producción | Cualquier fallo | Rollback automático |

Todos los jobs de análisis bloquean al job 3 (`needs`); por lo tanto, nada que falle un gate se publica ni se despliega.

### Políticas de GitHub y aprobaciones

| Política | Configuración |
|---|---|
| Ruleset de `main` | PR obligatorio con **1 aprobación**, revisión de `CODEOWNERS`, checks obligatorios en verde (pruebas, SonarCloud, revisión de dependencias, Git Flow, secretos y cumplimiento, imagen y staging), sin *force push* ni borrado |
| Ruleset de `develop` | PR obligatorio y checks en verde, sin *force push* ni borrado |
| Environment `production` | **Required reviewers**: el despliegue espera la aprobación de un integrante; solo `main` puede desplegar |
| Environment `staging` | Registro de cada despliegue de prueba |
| Security | *Dependency graph*, *Dependabot alerts* y *security updates*, *Secret scanning* con *push protection*, *Code scanning* (SARIF de Trivy) |

### Cumplimiento y auditoría

| Registro | Qué permite auditar |
|---|---|
| Pull requests | Quién propuso, quién revisó y aprobó, y qué checks pasaron en cada cambio |
| Historial del environment `production` | Quién aprobó cada despliegue, cuándo y desde qué commit |
| *Security → Code scanning* | Hallazgos de Trivy (imagen y configuración) con su estado |
| Artefactos de cada ejecución (90 días) | Reportes de pruebas y cobertura, SBOM, manifiestos renderizados |
| Anotación `kubernetes.io/change-cause` | Commit, ejecución y autor de cada revisión del Deployment |
| OpenSSF Scorecard | Puntaje de prácticas de seguridad del repositorio |
| CloudWatch `EVA_N2/CICD` | Despliegues, duración, cobertura, pruebas y vulnerabilidades por ejecución |

### Seguridad en la ejecución

| Capa | Configuración | Dónde |
|---|---|---|
| Pipeline | `GITHUB_TOKEN` de solo lectura por defecto; permisos por job; `persist-credentials: false` | `ci-cd.yml` |
| Secretos | Sin credenciales en el código. Tokens y llave SSH en **GitHub Secrets**; contraseñas de MySQL **aleatorias**, generadas en la EC2, en un Secret de Kubernetes **cifrado en reposo** | `infra/setup-ec2.sh` |
| Kubernetes | Namespace con **Pod Security Admission `restricted`**: sin root, sin escalada de privilegios, `capabilities: drop ALL`, `seccomp RuntimeDefault`; sistema de archivos de solo lectura en la API | `k8s/base/` |
| Red | **NetworkPolicy**: solo la API llega a MySQL; además **mTLS estricto** y **AuthorizationPolicy** de Istio por identidad | `k8s/base/networkpolicy.yaml`, `infra/observabilidad/istio/` |
| Acceso a la EC2 | SSH solo con llave (borrada del runner al terminar); huella del host verificada; Grafana, Kiali y Prometheus **no** se exponen a Internet (se accede por túnel SSH) | job 5, `scripts/tunel-observabilidad.sh` |

## 9. Escalabilidad y desempeño

| Parámetro | Valor | Dónde |
|---|---|---|
| `HorizontalPodAutoscaler` | 2 a 4 réplicas, objetivo 70 % CPU; *scale-up* de 1 pod por minuto; *scale-down* de 1 pod/min tras 5 min estables | `k8s/base/hpa.yaml` |
| `requests` / `limits` | API: 200m–1 CPU, 384–768 Mi · MySQL: 250m–1 CPU, 512 Mi–1 Gi | `deployment.yaml`, `mysql.yaml` |
| `ResourceQuota` | Namespace: 10 pods, 2 CPU / 3 Gi en requests, 8 CPU / 6 Gi en limits, 5 Gi de almacenamiento | `resourcequota.yaml` |
| `LimitRange` | Por contenedor: 100m / 128 Mi por defecto en requests; 500m / 512 Mi por defecto en limits; máximo 2 CPU / 1,5 Gi | `limitrange.yaml` |
| *Rolling update* | `maxSurge: 1`, `maxUnavailable: 0`; `preStop` de 10 s; apagado *graceful* de Spring de 20 s; `terminationGracePeriodSeconds: 40` | `deployment.yaml`, `application.yml` |
| `PodDisruptionBudget` | `minAvailable: 1` | `pdb.yaml` |
| Probes | `startup` (hasta 3 min), `liveness`, `readiness` (incluye la conexión a la BD) | `deployment.yaml` |
| Pipeline | Caché de Maven y de capas Docker; `concurrency` (un despliegue a producción a la vez; en PR se cancela la ejecución anterior); `timeout-minutes` por job | `ci-cd.yml` |

## 10. Despliegue continuo y trazabilidad (IE10)

**Despliegue continuo:** cada merge a `main` que pasa todos los gates queda esperando la aprobación del environment
`production`; al aprobarse, se despliega sin pasos manuales. Si el rollout o las pruebas de humo fallan, el pipeline
ejecuta `kubectl rollout undo` y producción vuelve a la revisión anterior.

**Cadena de trazabilidad** (ejemplo ilustrativo):

```
commit 3f2a9c1 (PR aprobado)  ─►  ejecución del pipeline  ─►  imagen <usuario>/ms-vehiculos:<SHA completo> en Docker Hub
   ─►  manifiestos renderizados (artefacto)  ─►  aprobación del environment  ─►  revisión del Deployment en k3s
       ("commit 3f2a9c1 (run <id>, por <autor>)")
```

| Eslabón | Cómo se registra |
|---|---|
| Cambio → revisión | PR con su revisor, checks y commits documentados |
| Commit → pipeline | Cada ejecución de Actions queda asociada a su commit (pestaña *Actions*, *badge*) |
| Pipeline → imagen | Tag de imagen = **SHA completo del commit**; etiquetas OCI `org.opencontainers.image.revision` y `source` |
| Imagen → manifiestos | `scripts/render-manifests.sh` fija la imagen exacta; el YAML final se guarda como artefacto `manifiestos` (90 días) |
| Manifiestos → producción | Aprobación en el environment `production` y anotación `kubernetes.io/change-cause` en cada revisión del Deployment |
| Historial de despliegues | GitHub **Environments** `staging` y `production`; en Docker Hub el tag `latest` apunta a la versión en producción |
| Contenido de la imagen | SBOM CycloneDX de cada build (artefacto `sbom`) |

Para consultar qué está corriendo en producción:

```bash
sudo k3s kubectl -n vehiculos rollout history deployment/ms-vehiculos
sudo k3s kubectl -n vehiculos get deploy ms-vehiculos -o jsonpath='{.spec.template.spec.containers[0].image}'
```

## 11. Kubernetes e Istio (IE10, IE12)

Manifiestos con **Kustomize**: una base común ([`k8s/base`](k8s/base)) y un *overlay* por entorno
([`staging`](k8s/overlays/staging), [`production`](k8s/overlays/production), que agrega el Ingress).

| Objeto | Archivo | Función |
|---|---|---|
| `Namespace` | `namespace.yaml` | Aísla la aplicación, aplica Pod Security `restricted` y lo incluye en el mesh de Istio (`istio.io/dataplane-mode: ambient`) |
| `ServiceAccount` | `serviceaccounts.yaml` | Identidades de la API y de MySQL (sin token montado); Istio las usa para autorizar |
| `Deployment` | `deployment.yaml` | API sin estado; *initContainer* que espera a MySQL; probes; `preStop` |
| `Service` | `service.yaml` | Balancea entre las réplicas listas |
| `HorizontalPodAutoscaler` | `hpa.yaml` | Escala de 2 a 4 réplicas por CPU |
| `PodDisruptionBudget` | `pdb.yaml` | Disponibilidad mínima durante mantenciones |
| `StatefulSet` + `Service` headless | `mysql.yaml` | Base de datos con identidad estable y volumen persistente (PVC 2 Gi) |
| `ConfigMap` / `Secret` | `configmap.yaml` / creado fuera de Git | Configuración separada del código y de las credenciales |
| `NetworkPolicy` | `networkpolicy.yaml` | Solo la API se conecta a MySQL (3306, y 15008 para el túnel HBONE de Istio) |
| `ResourceQuota` / `LimitRange` | `resourcequota.yaml` / `limitrange.yaml` | Límites de recursos del namespace |
| `Ingress` (Traefik) | `overlays/production/ingress.yaml` | Publica la API en el puerto 80 de la EC2 |

**Istio 1.32 en modo *ambient*** ([`infra/observabilidad/istio`](infra/observabilidad/istio)): un proxy por nodo
(**ztunnel**) cifra con mTLS el tráfico entre los pods del namespace, sin inyectar *sidecars*, por lo que convive con
Pod Security `restricted`.

| Política | Efecto |
|---|---|
| `PeerAuthentication` `mysql-mtls-estricto` | MySQL solo acepta conexiones cifradas con **mTLS** (`STRICT`) |
| `AuthorizationPolicy` `mysql-solo-desde-api` | Solo la identidad `cluster.local/ns/vehiculos/sa/ms-vehiculos` puede conectarse al puerto 3306 |

Docker Compose ([`docker-compose.yml`](docker-compose.yml)) se usa solo para el desarrollo local.

## 12. Monitoreo, logging y dashboards (IE11, IE12)

Se instala con [`infra/setup-observabilidad.sh`](infra/setup-observabilidad.sh) (idempotente).

```mermaid
flowchart LR
    api[Pods API<br/>/actuator/prometheus] --> prom[Prometheus]
    zt[ztunnel Istio] --> prom
    prom --> graf[Grafana<br/>dashboard EVA_N2]
    prom --> kiali[Kiali<br/>grafo del mesh]
    logs[Logs de los contenedores] --> fb[Fluent Bit] --> cwl[(CloudWatch Logs<br/>/eva-n2/vehiculos)]
    cwl -->|metric filter ERROR| cwm
    sonda[Sonda cada 60 s] --> cwm[(CloudWatch Metrics<br/>EVA_N2/ms-vehiculos)]
    ci[Pipeline job 5] --> cwc[(CloudWatch Metrics<br/>EVA_N2/CICD)]
    cwm --> al[Alarmas]
    cwm --> dash[Dashboard CloudWatch]
    cwc --> dash
    cwm --> graf
    cwc --> graf
```

| Componente | Qué registra |
|---|---|
| **Prometheus** | Métricas de la API (Micrometer: peticiones, latencia, errores, JVM) y métricas TCP del mesh (ztunnel) |
| **Grafana** | Dashboard *EVA_N2 · ms-vehiculos: operación y CI/CD* con tres filas: disponibilidad y errores (CloudWatch), tráfico de la API y red del mesh (Prometheus) y pipeline CI/CD (CloudWatch). Contenedor endurecido (no-root, solo lectura) |
| **Kiali** | Grafo del tráfico del namespace `vehiculos` y estado del mTLS |
| **Fluent Bit** | Envía los logs de los contenedores a CloudWatch Logs `/eva-n2/vehiculos` (retención 7 días) |
| **Sonda** | Cada 60 s publica `Disponibilidad`, `LatenciaMs` y `MemoriaNodoPct` en CloudWatch (`EVA_N2/ms-vehiculos`) |
| **Metric filter** | Cuenta las líneas `ERROR` de los logs como `ErroresAplicacion` |
| **Pipeline** | Al desplegar publica en `EVA_N2/CICD`: `DuracionPipelineMin`, `CoberturaLineasPct`, `PruebasEjecutadas`, `VulnerabilidadesImagen` y `Despliegues` |
| **Dashboard CloudWatch** | `EVA_N2-ms-vehiculos` (12 widgets): disponibilidad, latencia, errores y últimos errores de los logs, estado de las alarmas, CPU de la EC2, memoria del nodo y métricas del pipeline |

**Alarmas de CloudWatch** (opcionalmente con aviso por correo vía SNS):

| Alarma | Métrica | Condición |
|---|---|---|
| `eva2-api-no-disponible` | `Disponibilidad` (mínimo, 60 s) | < 1 en 2 de 3 minutos; sin datos cuenta como caída |
| `eva2-errores-aplicacion` | `ErroresAplicacion` (suma, 5 min) | ≥ 5 errores en 5 minutos |
| `eva2-memoria-alta` | `MemoriaNodoPct` (promedio, 60 s) | > 90 % en 3 de 5 minutos |
| `eva2-cpu-alta` | `AWS/EC2 CPUUtilization` (promedio, 5 min) | > 80 % durante 10 minutos |

**Acceso:** Grafana, Kiali y Prometheus no se publican a Internet. Se abren con un túnel SSH:

```bash
bash scripts/tunel-observabilidad.sh llave.pem <IP>
# Grafana http://localhost:3000 · Kiali http://localhost:20001 · Prometheus http://localhost:9090
```

CloudWatch se revisa en la consola de AWS (*CloudWatch → Dashboards → EVA_N2-ms-vehiculos* y *Alarms*).

## 13. Justificación técnica de las decisiones

### Decisiones de la EVA_N2

- **Kubernetes (k3s / kind) en vez de solo Docker Compose para la orquestación:** Bueno, Docker Compose es excelente para levantar entornos de desarrollo locales de manera rápida, pero no cuenta con los mecanismos nativos para autorrepararse, ni escalado automático ni gestión del tráfico en producción. Usar Kubernetes nos permite simular y operar un entorno real de producción, aprovechando funciones como la del balanceo de carga, su alta disponibilidad y gestión declarativa.
- **SonarCloud en vez de Snyk, y su complemento con Dependabot y Trivy:** Elegimos SonarCloud principalmente por su capacidad superior para analizar la calidad interna del código fuente. Para no descuidar la seguridad de las librerías externas y de las imágenes, lo complementamos con Dependabot, que actualiza las dependencias obsoletas en GitHub, y Trivy, que escanea vulnerabilidades en los paquetes del sistema operativo e imágenes Docker.
- **Puerto 22 abierto para el despliegue por SSH desde GitHub Actions:** Por una necesidad operativa más que nada, ya que es para que el corredor de GitHub Actions pueda conectarse mediante SSH de manera segura al servidor y ejecutar los comandos de despliegue. Para la seguridad se restringe el acceso con una autenticación por clave privada, además de dejar el puerto 80 abierto para el tráfico HTTP.
- **Imagen multi-stage, JRE Alpine, capas de Spring Boot y usuario no-root:**
  - **Multi-stage:** Nos permite compilar el proyecto en una etapa temporal y copiar solo el archivo final que termina en .jar a la imagen definitiva, evitando incluir herramientas de compilación pesadas.
  - **JRE Alpine:** Reduce el tamaño de la imagen al mínimo, al usar una base ejecutable de Java sobre una distribución liviana de Linux, mejorando la rapidez de descarga e inicio.
  - **Capas de Spring Boot:** Separa las dependencias que cambian poco del código de la aplicación que cambia seguido; se aprovecha el caché de Docker para acelerar las construcciones.
  - **Usuario no-root:** Evita que el contenedor ejecute la aplicación con privilegios de administrador "root", de modo que si un atacante compromete el contenedor, no tenga control sobre el sistema operativo host.
- **Construir la imagen una vez y promover el mismo archivo a staging y producción:** Garantiza que la misma imagen que fue probada con éxito en staging sea la que se despliegue en producción, eliminando el riesgo de "si funciona en la máquina" o fallos por diferencias en el proceso de compilación entre entornos.
- **Staging efímero en kind antes de producción:** Crear un entorno de staging temporal (quiere decir que se crea, se prueba y se destruye durante el pipeline de CI/CD) en kind, el cual permite validar el comportamiento real dentro de Kubernetes de forma económica y limpia. Asegura que no queden residuos de pruebas anteriores que puedan afectar a los nuevos despliegues.
- **Umbrales de cobertura (80 % / 70 %) y uso del Quality Gate:** Este actúa como filtro automático que bloquea el código que no cumple con los estándares mínimos de calidad. Establecer un umbral para el código nuevo asegura que el proyecto se mantenga testeado a medida que evoluciona, evitando la acumulación de costo adicional de desarrollo.
- **Valores del HPA y estrategia de rolling update:**
  - **requests / limits:** Indican a Kubernetes cuánta CPU y memoria necesita garantizar la app y cuál es el tope máximo que puede consumir para no dejar sin recursos a otros servicios.
  - **ResourceQuota:** Delimita el uso total del clúster por namespace para prevenir sobrecostos o saturación accidental.
  - **HPA (Horizontal Pod Autoscaler):** Aumenta o disminuye automáticamente el número de réplicas de la aplicación según la carga de trabajo.
  - **Rolling update:** Permite actualizar la aplicación sustituyendo pod por pod de manera gradual, logrando que el servicio se actualice sin interrupciones ni tiempo de caída (pod: es un grupo de uno o más contenedores que comparten almacenamiento, red y especificaciones de ejecución).
- **Acciones fijadas por SHA y la excepción documentada de Trivy para Spring Framework:**
  - **SHA fijado en las GitHub Actions:** Apuntar a un commit exacto en lugar de una etiqueta de versión evita que cambios maliciosos o fallos imprevistos introducidos por los creadores de la action afecten nuestro pipeline.
  - **Excepción de Trivy:** Se documenta la excepción de la vulnerabilidad en Spring Framework tras verificar que es un riesgo aceptado temporalmente mientras el proveedor libera un parche, evitando bloquear el despliegue de manera innecesaria.

### Decisiones de la EFT

_(Pendiente: redactar por el equipo, sin IA.)_ Temas a justificar:

- Git Flow en vez de GitHub Flow o *trunk-based development*.
- Docker Hub como registro de la imagen y el esquema de tags (`<SHA>`, `develop`, `latest`).
- Ejecutar las pruebas dentro del contenedor además del job 1.
- Qué hallazgos detienen el pipeline y cuáles solo se reportan (umbrales de cada gate).
- Aprobación manual antes de producción en vez de despliegue totalmente automático.
- Istio en modo *ambient* en vez de *sidecar*.
- Prometheus/Grafana y CloudWatch en conjunto, y los umbrales de las alarmas.

## 14. Cómo ejecutarlo

### Desarrollo local (Docker Compose)

```bash
cp .env.example .env          # cambiar las contraseñas
docker compose up --build
# http://localhost:9004/swagger-ui/index.html
```

### Pruebas y cobertura

```bash
cd ms-vehiculos
./mvnw verify                 # reporte en target/site/jacoco/index.html
docker build --target test .  # las mismas pruebas, dentro del contenedor
```

### Kubernetes local (kind)

```bash
docker build -t ghcr.io/chelo11/ms-vehiculos:local ms-vehiculos
kind create cluster --name local
kind load docker-image ghcr.io/chelo11/ms-vehiculos:local --name local
kubectl apply -f k8s/base/namespace.yaml
kubectl -n vehiculos create secret generic mysql-credentials \
  --from-literal=root-password=root-local --from-literal=username=vehiculos --from-literal=password=pass-local
bash scripts/render-manifests.sh staging ghcr.io/chelo11/ms-vehiculos local | kubectl -n vehiculos apply -f -
kubectl -n vehiculos rollout status statefulset/mysql --timeout=300s
kubectl -n vehiculos rollout status deployment/ms-vehiculos --timeout=420s
kubectl -n vehiculos port-forward svc/ms-vehiculos 8080:80 &
bash scripts/smoke-test.sh http://localhost:8080 --crud
```

### Preparar la instancia de producción (una sola vez)

Requisitos: Ubuntu, **t3.medium** (4 GB RAM), volumen de **20 GiB**, Security Group con los puertos **22** y **80**
abiertos, una **Elastic IP** y el perfil de instancia **LabInstanceProfile** (permite publicar en CloudWatch).

```bash
scp -i llave.pem infra/setup-ec2.sh ubuntu@<IP>:~
ssh -i llave.pem ubuntu@<IP> 'bash setup-ec2.sh'
```

El script es idempotente: expande el disco al tamaño del volumen, agrega 2 GB de swap, instala k3s con cifrado de
Secrets, crea el namespace y genera el Secret de MySQL con contraseñas aleatorias.

Para la observabilidad, con el repositorio copiado en la instancia:

```bash
bash infra/setup-observabilidad.sh
ALERTA_EMAIL=correo@dominio bash infra/setup-observabilidad.sh   # opcional: aviso de las alarmas por correo
```

En la instancia, el *hop limit* de IMDSv2 debe ser 2 para que los pods obtengan las credenciales del rol sin usar
`hostNetwork`.

### Después de reiniciar el laboratorio (AWS Academy)

Al terminar la sesión del laboratorio la instancia se detiene; k3s, Istio, la observabilidad y los datos de MySQL se
conservan.

1. Si la instancia **no** tiene Elastic IP, copiar la nueva IP pública en la variable `EC2_HOST`.
2. Ejecutar el pipeline manualmente en `main`: *Actions → CI/CD ms-vehiculos → Run workflow*, y aprobar el despliegue.

## 15. Configuración requerida

**SonarCloud:** en el proyecto `chelo11_EVA_N2` → *Administration → Analysis Method*, desactivar
**Automatic Analysis**. El análisis lo hace el pipeline; si queda activo, el job 2 falla.

**GitHub** → *Settings → Secrets and variables → Actions*:

| Nombre | Tipo | Contenido |
|---|---|---|
| `SONAR_TOKEN` | Secret | Token de SonarCloud (*My Account → Security*) |
| `DOCKERHUB_USERNAME` | Variable | Usuario de Docker Hub (Docker ID: no es el correo y puede no coincidir con el usuario de GitHub; la imagen queda como `<usuario>/ms-vehiculos`) |
| `DOCKERHUB_TOKEN` | Secret | *Personal access token* de Docker Hub con permiso *Read & Write* |
| `EC2_SSH_KEY` | Secret | Contenido completo de la llave privada `.pem` |
| `EC2_HOST` | **Variable** | IP pública o Elastic IP de la instancia. Si existe como Variable y como Secret, **manda la Variable** |
| `EC2_USER` | Variable (opcional) | `ubuntu` (valor por defecto) |
| `EC2_KNOWN_HOSTS` | Secret (opcional) | Huella SSH fijada: salida de `ssh-keyscan -t ed25519 <IP>` |

Sin `DOCKERHUB_USERNAME` y `DOCKERHUB_TOKEN` el pipeline sigue funcionando (staging y producción reciben la imagen como
archivo), pero muestra un aviso y no publica en Docker Hub.

**GitHub → Settings:**

| Dónde | Qué configurar |
|---|---|
| *Rules → Rulesets* | `main`: *Require a pull request* (1 aprobación, revisión de Code Owners), *Require status checks* (`1 · Pruebas unitarias y cobertura`, `2 · Calidad y seguridad del codigo (SonarCloud)`, `Revision de dependencias del PR`, `Git Flow - rama de origen del PR`, `Seguridad - secretos y cumplimiento (Trivy)`, `3 · Imagen Docker + escaneo de vulnerabilidades (Trivy)`, `4 · Despliegue en staging (Kubernetes efimero con kind)`), *Block force pushes*, *Restrict deletions*. `develop`: PR y los mismos checks |
| *Environments → production* | *Required reviewers* (integrantes del equipo) y *Deployment branches*: solo `main` |
| *Advanced Security* | *Dependency graph*, *Dependabot alerts*, *Dependabot security updates*, *Secret scanning* y *Push protection* |
| *Collaborators* | Ambos integrantes con permiso de escritura (para revisar y aprobar) |

## 16. Indicadores de evaluación y evidencia

| IE | Qué se pide | Evidencia |
|---|---|---|
| IE1 | Estrategia de ramas | §4, [`CONTRIBUTING.md`](CONTRIBUTING.md) |
| IE2 | Dockerfile | §6, [`ms-vehiculos/Dockerfile`](ms-vehiculos/Dockerfile) |
| IE3 | Flujo de funcionalidades y correcciones con PR | §4 (PRs de *feature*, *release*, *hotfix* y *back-merge*) |
| IE4 | Pipeline en GitHub Actions | §5, [`ci-cd.yml`](.github/workflows/ci-cd.yml) |
| IE5 | Documentación del modelo de ramas y commits | §4, [`CONTRIBUTING.md`](CONTRIBUTING.md), [`.gitmessage`](.gitmessage), historial de commits |
| IE6 | Construcción de la imagen | §6, job 3 |
| IE7 | Pruebas en el contenedor y publicación en Docker Hub | §6, §7, job 3, imagen [`enter11/ms-vehiculos`](https://hub.docker.com/r/enter11/ms-vehiculos) |
| IE8 | SonarQube/SonarCloud en PRs, escaneo de dependencias y de secretos | §8, jobs 2, `dependency-review` y `compliance` |
| IE9 | Disparadores y gates que detienen el pipeline | §5, §8 *Gates* |
| IE10 | Despliegue continuo en Kubernetes | §10, §11, jobs 4 y 5 |
| IE11 | Monitoreo y logging | §12 (Prometheus, Fluent Bit, CloudWatch Logs, alarmas) |
| IE12 | Istio, CloudWatch y dashboards | §11 (Istio ambient), §12 (Grafana, Kiali, dashboard de CloudWatch) |
| IE13 | Pruebas de aceptación, políticas de aprobación, cumplimiento y auditoría | §7, §8 *Políticas de GitHub* y *Cumplimiento y auditoría* |

## 17. Declaración de uso de IA

Declaración realizada según la pauta y la guía de [bibliotecas.duoc.cl/ia](https://bibliotecas.duoc.cl/ia).

| Herramienta | Uso |
|---|---|
| Claude (Anthropic), vía Claude Code | **EVA_N2:** generó borradores de: Dockerfile, workflow de GitHub Actions, configuración de Dependabot, manifiestos de Kubernetes, scripts (`scripts/`, `infra/`), `docker-compose.yml`, excepciones de Trivy (`.github/trivy/trivyignore`), pruebas de los controladores y las partes descriptivas del README. Modificó `pom.xml` (JaCoCo, SonarCloud, Actuator y versiones de Tomcat y Jackson con parches de seguridad) y `application.yml` (credenciales por variables de entorno y health checks). Con autorización del equipo, ejecutó la preparación de la instancia EC2 (`infra/setup-ec2.sh`, instalación de k3s) y verificaciones técnicas: compilación y pruebas locales, revisión de dependencias en OSV y prueba de Docker Compose. **EFT:** generó borradores de la documentación del modelo de ramas (`CONTRIBUTING.md`, plantilla de PR, `CODEOWNERS`, `.gitmessage`), los jobs de Git Flow, de secretos y cumplimiento y de publicación en Docker Hub, la etapa de pruebas del Dockerfile, las pruebas de integración y de aceptación, la funcionalidad de ejemplo `?disponible=` con sus pruebas, el workflow de OpenSSF Scorecard, la observabilidad (`infra/observabilidad/`, `infra/setup-observabilidad.sh`, `scripts/tunel-observabilidad.sh`), las partes descriptivas de este README (secciones 1 a 12 y 14 a 16) y un borrador de la presentación. Con autorización del equipo, instaló la observabilidad en la EC2 y diagnosticó fallas del pipeline. En las secciones 13 y 18 la IA solo dejó los títulos y la lista de temas a justificar; su contenido lo redacta el equipo. En la sección 13 la IA además corrigió formato y ortografía, y en la sección 17 eliminó restos de un conflicto de merge, sin cambiar las ideas ni las justificaciones del equipo. |

Se levanta la instancia de AWS, donde se cambia de una t3.micro a una t3 medium, ya que la t3 micro tenia 908 MB de RAM y ya usaba 404 MB antes de instalar nada y se necesitaba correr MySQL, donde cada pod de la API usa unos 220 MiB, MYSQL unos 230 y el nodo completo unos 1.9 GB.
Las reservas suman 1.280MiB y la t3 medium tiene 4gb y 2vCPU, por eso se amplia el disco a 20 Gb así quedan 13 GB libres, ademas dentro de el levantamiento de la instancia tenia una IP publica que cada vez que se reincia la instancia cambia automaticamente, por eso el pipeline se guarda en el EC2-HOST con una ip fija o elasctica , se reinicia el laboratorio y produccion volvio sola en un aproximado de 40 segundos sin tocar nada.
En cuanto a los puertos 22 y 80 , el pipeline usa el 22 para desplegar por SSH, mientras que los runners de GitHub no tiene una ip fija y la entrada es solo con la llave privada .pem, el puerto 80, es por donde Traefik, el ingress publica la API a los usuarios y el pipeline hace una prueba desde internet ue detecta si el 80 esta cerrado.
Se desactivo el Automatic Analysus de SonarCloud, ya que sis e ejecuta el analisis desde el pipeline con el analisis automatico activo, el job falla. El analisis automatico no lee la cobertura de Jacoco que es una de sus politicas de calidad y el Dependency graph se activa, sin el, el job de revision de dependecias fallaba en todos los pull.
Se aprobó la instalacion de k3s en la instancia y los merges a main , y el sistema incluso bloqueo que yo hiciera los merges sin revision, lo que ayudo como autentificador de dos pasos.


Referencia: Anthropic. (2026). *Claude* (versión Opus 5.5) [Modelo de lenguaje de gran tamaño]. https://claude.ai

## 18. Conclusiones y reflexiones individuales

### Evaluación Final Transversal

_(Pendiente: redactar por el equipo y cada integrante, sin IA.)_

#### Conclusiones del equipo

_(Pendiente.)_

#### Reflexión individual · Marcelo Acevedo Alarcón

_(Pendiente.)_

#### Reflexión individual · Daniel Ríos Valle

_(Pendiente.)_

### Evaluación Parcial N°2

#### Conclusiones del equipo

Como equipo, podemos concluir que el pipeline implementado cumple de forma solida con su objetivo fundamental, garantiza el flujo de integración y despliegue continuo automatizado y auditable, consideramos que el valor real de esta evaluación no estuvo en que el código corriera, sino mas bien en comprobar como la automatización actuó como una red de seguridad y validamos el self-healing de kubernetes cuando se logro reestablecer sola en unos 40 segundos tras reiniciar el laboratorio, asique despues de todo quedamos a la espera de poder seguir practicando y mejorando nuestras habilidades en este ambito para tambien mejorar nuestro entendimiento sobre estas practicas.

#### Reflexión individual · Marcelo Acevedo Alarcón

Creo que entendí con esto la diferencia de que "algo funcione en mi PC" y "el sistema esta en producción", porque digo esto, porque yo que me encargue de levantar la instancia, lo viví directamente con la infraestructura de AWS , en mi equipo el servicio de momento levanto bien, pero llevarlo a la t3 micro en AWS el servidor colapsaba, la RAM de 907MB no alcanzaba para correr lo que necesitábamos, asique se tomo la decisión de escalar a una t3.medium y ampliar el disco, además de que la ip cambiaba cada vez que reincibamos, se cortaban los despliegues hasta que configure una Elastic IP para que se estabilize. Sumado a esto comento tambien lo que me costo entender que fue el comportamiento de los Pod de kubernetes, aun me cuesta un poco pero comprendi que el autoescalado no se configura solo con formas teoricas, sino que ajustando las metricas con datos de consumo reales y bueno la IA fue demasiado util para sugerir y cumplir con algunos pasos que me costaba hacer o no comprendia.

#### Reflexión individual · Daniel Ríos Valle

Mi contribucion principal estuvo en el pipeline de Github, con la seguridad de las dependencias y ayudar a revisar el codigo, aunque derrepente el problema que me marco fue cuando el trivy bloqueo el build por vulnerabilidades, sumado al fallo inicial del SonarCloud porque no encontraba el codigo nuevo con el cual comparar en el quality gate, asique me toco actualizar las librerias a versiones seguras, aprendi a la fuerza que la seguridad en la cadena de sumnistro cuando fijamos las acciones en github por sha y la IA nos ayudo en varios manifiestos de kubertenets pero fue completamente incapaz de aplciar criterios de gobernanza, por lo que nosotros fuimos quienes ejercimos la aprobacion humana de decidir que riesgos asumir en las dependencias.
