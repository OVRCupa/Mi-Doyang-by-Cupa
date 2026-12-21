/// Cómo se reparten las secciones de administración (cambio del 19 dic).
///
/// Números de sección de `VistaRecepcionWindows`:
/// 0 Caja · 1 Integrantes y Familias · 2 Exámenes y Cintas · 3 Equipo y Tienda
/// 4 Torneos CUPA · 5 Ajustes · 6 Grupos y Horarios · 7 Nómina y Puestos
/// 8 Precio de exámenes.
///
/// - **Recepción**: Caja, Equipo y Tienda, Nómina (solo dueño) y Precios, en
///   una sola fila con el mismo estilo que Tatami.
/// - **Integrantes**: Integrantes y Familias, y Grupos y Horarios.
/// - **Tatami**: pase de lista, todo Exámenes (crear, organizar, evaluar e
///   historial, desde el 20 dic), Torneos CUPA y Grupos.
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
          seccionEquipo,
          if (esDueno) seccionNomina,
          seccionPrecios,
        ],
      GrupoSecciones.integrantes => const <int>[seccionIntegrantes, seccionGrupos],
      GrupoSecciones.ajustes => const <int>[seccionAjustes],
      GrupoSecciones.torneos => const <int>[seccionTorneos],
    };
