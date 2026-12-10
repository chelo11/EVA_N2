# Guía de contribución · EVA_TRANVERSAL (`ms-vehiculos`)

Convenciones del repositorio: modelo de ramas, flujo de trabajo con Git, mensajes de commit,
pull requests, versionado y aprobaciones. Todo cambio llega a producción siguiendo estas reglas.

---

## 1. Modelo de ramas (Git Flow)

```mermaid
gitGraph
    commit id: "v1.0.0" tag: "v1.0.0"
    branch develop
    checkout develop
    branch feature/filtro-vehiculos-disponibles
    checkout feature/filtro-vehiculos-disponibles
    commit id: "feat: filtro"
    commit id: "test: filtro"
    checkout develop
    merge feature/filtro-vehiculos-disponibles id: "PR feature → develop"
    checkout main
    merge develop id: "PR develop → main" tag: "v1.1.0"
    branch hotfix/validar-anio-futuro
    checkout hotfix/validar-anio-futuro
    commit id: "fix: año futuro"
    checkout main
    merge hotfix/validar-anio-futuro id: "PR hotfix → main" tag: "v1.1.1"
    checkout develop
    merge main id: "back-merge"
```

| Rama | Propósito | Se crea desde | Se integra en | Qué ejecuta el pipeline |
|---|---|---|---|---|
| `main` | Código **en producción**. Cada commit de `main` es una versión desplegada | — (permanente) | — | Push (merge de un PR): pruebas, análisis, imagen, staging y **despliegue a producción con aprobación** |
| `develop` | **Integración** de las funcionalidades terminadas; base de la próxima versión | `main` (una vez) | `main`, por PR | Push: pruebas, análisis, imagen publicada en Docker Hub (`:develop`) y staging. PR a `main`: todo lo anterior más SonarCloud sobre el PR |
| `feature/<descripcion>` | Una funcionalidad nueva, aislada hasta que esté lista | `develop` | `develop`, por PR | PR a `develop`: pruebas, análisis, imagen y staging |
| `hotfix/<descripcion>` | Corrección urgente de un error en producción | `main` | `main`, por PR, y luego `main` → `develop` (*back-merge*) | PR a `main`: igual que una release |

Reglas:

- **Nadie hace push directo a `main` ni a `develop`**: todo cambio entra por pull request.
- Las ramas `feature/*` y `hotfix/*` son **temporales**: se borran al integrarse.
- El nombre describe el cambio en minúsculas y con guiones (*kebab-case*):
  `feature/filtro-vehiculos-disponibles`, `hotfix/validar-anio-futuro`.

## 2. Flujo de trabajo con Git

### Nueva funcionalidad (`feature`)

```bash
git switch develop
git pull origin develop                          # partir de la última versión integrada
git switch -c feature/filtro-vehiculos-disponibles
# ... cambios en el código y sus pruebas ...
git add <archivos>
git commit                                       # mensaje según la sección 3
git push -u origin feature/filtro-vehiculos-disponibles
# GitHub: Compare & pull request  →  base: develop
# El pipeline corre sobre el PR; un revisor aprueba; Merge pull request; Delete branch
```

### Versión a producción (`develop` → `main`)

```bash
# GitHub: New pull request  →  base: main  ·  compare: develop
# Checks en verde + aprobación → Merge → el pipeline pide aprobación del environment "production"
git switch main && git pull origin main
git tag -a v1.1.0 -m "v1.1.0: filtro de vehículos disponibles"
git push origin v1.1.0
```

### Corrección urgente (`hotfix`)

```bash
git switch main
git pull origin main
git switch -c hotfix/validar-anio-futuro
# ... corrección + prueba que reproduce el error ...
git commit
git push -u origin hotfix/validar-anio-futuro
# GitHub: pull request  →  base: main   (checks + aprobación + merge)
git switch main && git pull origin main
git tag -a v1.1.1 -m "v1.1.1: rechazar años futuros"
git push origin v1.1.1
# Back-merge: la corrección también debe quedar en develop
# GitHub: New pull request  →  base: develop  ·  compare: main   (develop está protegida)
```

## 3. Mensajes de commit (Conventional Commits 1.0.0)

```
<tipo>(<alcance>): <resumen en imperativo, máx. 72 caracteres>

Qué se hizo:
- cambio concreto 1
- cambio concreto 2

Cómo se verificó:
- prueba / ejecución que lo confirma

Refs: #<número de issue o PR>
```

| Tipo | Cuándo usarlo | Ejemplo |
|---|---|---|
| `feat` | Funcionalidad nueva | `feat(api): filtrar vehiculos por disponibilidad` |
| `fix` | Corrección de un error | `fix(api): rechazar anio de fabricacion futuro` |
| `test` | Pruebas nuevas o corregidas | `test(integracion): agregar pruebas con H2` |
| `build` | Dockerfile, Maven, dependencias | `build(docker): ejecutar pruebas dentro del contenedor` |
| `ci` | Pipeline de GitHub Actions | `ci: disparar en push a develop y PR a main` |
| `deploy` / `k8s` | Manifiestos y despliegue | `k8s: agregar PodDisruptionBudget` |
| `docs` | Solo documentación | `docs: documentar el modelo de ramas` |
| `refactor` | Cambio interno sin cambiar el comportamiento | `refactor(service): extraer validacion de patente` |
| `chore` / `deps` | Mantenimiento, actualizaciones | `deps(maven): bump springdoc a 2.10.1` |

- El **cuerpo es obligatorio** salvo en cambios triviales: explica qué cambió, cómo y cómo se verificó.
- Un commit = un cambio lógico. Nada de "varios arreglos".
- Plantilla local: `git config commit.template .gitmessage`.

## 4. Pull requests

- Se usa la plantilla [`.github/pull_request_template.md`](.github/pull_request_template.md).
- **Checks obligatorios** (no se puede integrar si alguno falla):
  `1 · Pruebas unitarias y cobertura`, `2 · Calidad y seguridad del codigo (SonarCloud)`,
  `3 · Imagen Docker + escaneo de vulnerabilidades (Trivy)`,
  `4 · Despliegue en staging (Kubernetes efimero con kind)`, `Revision de dependencias del PR`,
  `Seguridad - secretos y cumplimiento (Trivy)` y `Git Flow - rama de origen del PR`.
- **Rama de origen según el destino** (lo valida el check `Git Flow - rama de origen del PR`):

  | Destino | Ramas de origen permitidas |
  |---|---|
  | `main` | `develop` (release) o `hotfix/<descripcion>` |
  | `develop` | `feature/<descripcion>`, `hotfix/<descripcion>`, `main` (*back-merge*) o Dependabot |

  Un PR desde otra rama (por ejemplo `feature/*` directo a `main`) hace fallar el pipeline. El check
  además advierte si el título del PR no sigue la sección 3.
- **Al menos 1 aprobación** de un integrante distinto del autor ([`CODEOWNERS`](.github/CODEOWNERS)).
- Todas las conversaciones del PR deben quedar resueltas antes de integrar.
- Después del merge se borra la rama.

## 5. Versionado

- Versionado semántico en `main`: `vMAJOR.MINOR.PATCH`.
  - `MINOR` sube con cada release desde `develop` (funcionalidades nuevas).
  - `PATCH` sube con cada `hotfix`.
- La imagen Docker se etiqueta además con el **SHA del commit**, que la liga a su código exacto.

## 6. Protecciones y aprobaciones en GitHub

| Dónde | Configuración |
|---|---|
| *Settings → Rules*: `main` | Requiere PR, 1 aprobación (con revisión de Code Owners), checks obligatorios de la sección 4, sin *force push* ni borrado |
| *Settings → Rules*: `develop` | Requiere PR y checks obligatorios, sin *force push* ni borrado |
| *Settings → Environments → production* | **Required reviewers**: el despliegue a producción espera la aprobación de un integrante |
| *Settings → Advanced Security* | Dependency graph, Dependabot alerts, Secret scanning y *push protection* |

## 7. Justificación del modelo de ramas

> ✍️ **Sección a redactar por el equipo, sin apoyo de IA** (la pauta exige que las justificaciones
> técnicas sean propias): por qué Git Flow frente a GitHub Flow y trunk-based development
> para este proyecto.

_(Pendiente: redactar por el equipo.)_
