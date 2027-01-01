import 'caja_tickets.dart';
import 'gastos.dart';

/// Cómo le fue a la academia en un mes. Solo para el dueño.
class ReporteMes {
  /// `2027-01`.
  final String periodo;
  final int cobradoCentavos;
  final Map<TipoCargo, int> cobradoPorTipo;
  final Map<MetodoPago, int> cobradoPorMetodo;
  final int recibos;
  final int recibosCancelados;
  final Map<CategoriaGasto, int> gastosPorCategoria;
  final int sueldosCentavos;

  /// Mensualidades de este mes: lo que se cobró de ellas y lo que suman.
  final int mensualidadesCentavos;
  final int mensualidadesPagadasCentavos;

  /// Lo que deben las familias hoy, de cualquier mes.
  final int porCobrarHoyCentavos;
  final int alumnosActivosHoy;
  final int altas;
  final int bajas;

  /// `null` = no se pasó lista en el mes.
  final List<({String nombre, int alumnos, int? asistenciaPct})> grupos;
  final int prospectosNuevos;
  final int prospectosInscritos;

  const ReporteMes({
    required this.periodo,
    required this.cobradoCentavos,
    required this.cobradoPorTipo,
    required this.cobradoPorMetodo,
    required this.recibos,
    required this.recibosCancelados,
    required this.gastosPorCategoria,
    required this.sueldosCentavos,
    required this.mensualidadesCentavos,
    required this.mensualidadesPagadasCentavos,
    required this.porCobrarHoyCentavos,
    required this.alumnosActivosHoy,
    required this.altas,
    required this.bajas,
    required this.grupos,
    required this.prospectosNuevos,
    required this.prospectosInscritos,
  });

  int get gastosCentavos => gastosPorCategoria.values.fold(0, (s, v) => s + v);

  /// Lo que quedó: cobrado menos gastos y sueldos.
  int get quedoCentavos => cobradoCentavos - gastosCentavos - sueldosCentavos;
}
