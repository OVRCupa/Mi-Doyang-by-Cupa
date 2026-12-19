/// Cómo se reparten las secciones de administración (cambio del 19 dic).
///
/// Números de sección de `VistaRecepcionWindows`:
/// 0 Caja · 1 Integrantes y Familias · 2 Exámenes y Cintas · 3 Equipo y Tienda
/// 4 Torneos CUPA · 5 Ajustes · 6 Grupos y Horarios · 7 Nómina y Puestos
/// 8 Precio de exámenes.
///
/// - **Recepción**: Caja, Nómina (solo dueño) y Exámenes. Equipo y Tienda va
///   como pestaña dentro de Caja, y los precios como pestaña dentro de Exámenes.
/// - **Integrantes**: Integrantes y Familias, y Grupos y Horarios.
/// - **Tatami**: pase de lista, evaluar examen y Torneos CUPA.
/// - **Ajustes**: el engrane de arriba.
library;

enum GrupoSecciones { recepcion, integrantes, ajustes, torneos }

const int seccionCaja = 0;
const int seccionIntegrantes = 1;
const int seccionExamenes = 2;
const int seccionEquipo = 3;
const int seccionTorneos = 4;
const int seccionAjustes = 5;
const int seccionGrupos = 6;
const int seccionNomina = 7;
const int seccionPrecios = 8;

GrupoSecciones grupoDeSeccion(int seccion) => switch (seccion) {
      seccionIntegrantes || seccionGrupos => GrupoSecciones.integrantes,
      seccionAjustes => GrupoSecciones.ajustes,
      seccionTorneos => GrupoSecciones.torneos,
      _ => GrupoSecciones.recepcion,
    };

/// Las pestañas principales que se ven en el menú de cada grupo.
List<int> seccionesDelGrupo(GrupoSecciones grupo, {required bool esDueno}) =>
    switch (grupo) {
      GrupoSecciones.recepcion => <int>[
          seccionCaja,
          if (esDueno) seccionNomina,
          seccionExamenes,
        ],
      GrupoSecciones.integrantes => const <int>[seccionIntegrantes, seccionGrupos],
      GrupoSecciones.ajustes => const <int>[seccionAjustes],
      GrupoSecciones.torneos => const <int>[seccionTorneos],
    };

/// Equipo vive dentro de Caja y los precios dentro de Exámenes: en el menú se
/// marca la pestaña que los contiene.
int pestanaPrincipalDe(int seccion) => switch (seccion) {
      seccionEquipo => seccionCaja,
      seccionPrecios => seccionExamenes,
      _ => seccion,
    };

/// Pestañas internas de una sección: (número de sección, nombre).
List<(int, String)> subpestanasDe(int seccion) => switch (pestanaPrincipalDe(seccion)) {
      seccionCaja => const <(int, String)>[
          (seccionCaja, 'Cobrar'),
          (seccionEquipo, 'Equipo y Tienda'),
        ],
      seccionExamenes => const <(int, String)>[
          (seccionExamenes, 'Exámenes y Cintas'),
          (seccionPrecios, 'Precios'),
        ],
      _ => const <(int, String)>[],
    };
