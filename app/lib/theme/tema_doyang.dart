import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

/// Tokens oficiales de color de **Mi Doyang by Cupa** (guía de rediseño 2027):
/// papel cálido, tarjetas blancas con borde arena, azul marino #031D38, rojo
/// #B20602, estados en verde y ámbar, y acento editable por academia con
/// validación automática WCAG 2.1 AA.
///
/// Regla de arquitectura: ningún archivo fuera de `lib/theme/` puede usar
/// constructores crudos de color ni paletas por defecto de Flutter.
abstract final class ColoresDoyang {
  // Superficies jerarquizadas (evita que todas las tarjetas pesen igual)
  static const papelDobok = Color(0xFFF7F5F0); // Fondo papel cálido (guía de rediseño 2027)
  static const superficieTatami = Color(0xFFFFFFFF); // Tarjeta primaria elevada
  static const superficieAlterna = Color(0xFFF1EDE5); // Bloque interno / fila alterna
  static const superficieDestacadaOscura = Color(0xFF031D38); // Banda hero / KPI protagonista
  static const esqueletoCarga = Color(0xFFEAE5DB);

  // Bordes con jerarquía clara
  static const bordePiedra = Color(0xFFDDD6CA); // Contorno neutro en reposo
  static const bordeFuerte = Color(0xFFC4BAA8); // Contorno de controles secundarios
  static const bordeActivo = Color(0xFF1F4FD1); // Foco / selección por defecto

  // Tintas tipográficas verificadas WCAG AA/AAA
  static const tintaCinturonNegro = Color(0xFF031D38); // Titulares, barra lateral, montos
  static const azulMarinoMedio = Color(0xFF0B2A4D); // Gradiente institucional
  static const tintaPrincipal = Color(0xFF151A22); // Cuerpo primario
  static const tintaGrafito = Color(0xFF4A5260); // Etiquetas y metadatos (>= 7:1 sobre papel)

  // Colores semánticos del dojang
  static const azulChung = Color(0xFF1F4FD1); // Acción primaria / Chung
  static const azulBrillante = Color(0xFF3B82F6);
  static const fondoAzulSuave = Color(0xFFE8EEFB);
  static const selloHong = Color(0xFFB20602); // Sello coreano / Hong / Alerta
  static const fondoHongSuave = Color(0xFFFBEAE9);
  static const jadeAprobado = Color(0xFF146C43); // Al corriente / Pagado / Presente
  static const fondoJadeSuave = Color(0xFFE3F2E9);
  static const ambarTatami = Color(0xFF8A5300); // Por vencer / Cola local
  static const fondoAmbarSuave = Color(0xFFFFF4DB);
  static const doradoDan = Color(0xFFD4AF37); // Grados Dan / Medalla de oro
  static const plataTorneo = Color(0xFF64748B);
  static const bronceTorneo = Color(0xFF9A5824);
  static const bordeCintaBlanca = Color(0xFF8C97A8);
  static const sombraSuave = Color(0x10031D38);
  static const sombraElevada = Color(0x1C031D38);
  static const transparente = Color(0x00000000);

  // Tokens oficiales exactos de la suite OVR CUPA (#031D38, #B20602, #111111, #F2F2F2)
  static const logoTextoClaro = Color(0xFFF2F2F2);
  static const logoTextoOscuro = Color(0xFF111111);
  static const logoAzulSobreClaro = Color(0xFF031D38);
  static const logoYangSobreClaro = Color(0xFF031D38);
  static const logoRojoSobreClaro = Color(0xFFB20602);
  static const logoAzulSobreOscuro = Color(0xFF031D38);
  static const logoRojoSobreOscuro = Color(0xFFB20602);

  /// Presets de colores institucionales que cada academia puede elegir con 1 clic.
  static const presetsColorAcademia = <(String, String)>[
    ('CUPA Azul', '#1D58D8'),
    ('Marino Dojang', '#0F2A55'),
    ('Rojo Hong', '#B8201E'),
    ('Verde Tatami', '#147542'),
    ('Naranja Tigre', '#C2410C'),
    ('Grafito Negro', '#1E293B'),
  ];

  /// Encabezado sólido. La guía de rediseño 2027 quita los degradados; se
  /// conserva la firma para no romper las pantallas que lo usan.
  static LinearGradient gradienteEncabezado(String colorPrimarioHex) {
    final base =
        Color.lerp(tintaCinturonNegro, primarioAcademiaAccesible(colorPrimarioHex), 0.18) ??
            tintaCinturonNegro;
    return LinearGradient(colors: <Color>[base, base]);
  }

  /// Tarjeta protagonista sólida en azul marino (sin degradado).
  static LinearGradient gradienteProtagonista(String colorPrimarioHex) {
    return const LinearGradient(
      colors: <Color>[superficieDestacadaOscura, superficieDestacadaOscura],
    );
  }

  /// Convierte una cadena hexadecimal `#RRGGBB` en [Color].
  static Color desdeHex(String hex) => Color(hexAArgb(hex));

  /// Devuelve el color primario de la academia garantizando contraste
  /// WCAG 2.1 AA (>= 4.5:1) sobre texto claro `#F7F5F0`.
  static Color primarioAcademiaAccesible(String colorPrimarioHex) {
    final argbAjustado = asegurarContrasteWcagAA(
      hexAArgb(colorPrimarioHex),
      fondoArgb: 0xFFF7F5F0,
      minimo: 4.5,
    );
    return Color(argbAjustado);
  }

  /// Devuelve el color de texto (`#031D38` o `#FFFFFF`) con mayor contraste
  /// WCAG sobre el fondo indicado en hexadecimal.
  static Color textoSobreHex(String fondoHex) {
    final argbFondo = hexAArgb(fondoHex);
    final contrasteNegro = calcularRazonContraste(0xFF031D38, argbFondo);
    final contrasteBlanco = calcularRazonContraste(0xFFFFFFFF, argbFondo);
    return contrasteNegro >= contrasteBlanco
        ? tintaCinturonNegro
        : superficieTatami;
  }
}

/// Escala tipográfica oficial en `dp`.
abstract final class EscalaTipograficaDoyang {
  static const metadato = 12.0;
  static const celda = 14.0;
  static const cuerpo = 16.0;
  static const subtitulo = 17.0;
  static const seccion = 20.0;
  static const encabezado = 24.0;
  static const cifraKpi = 28.0;
  static const granTotal = 32.0;
  static const marcadorPrincipal = 44.0;
}

/// Dimensiones, ritmo espacial de 4/8 dp, radios jerárquicos y objetivos táctiles.
abstract final class DimensionesDoyang {
  static const espacioXs = 4.0;

  /// Lo menos que se separan dos botones cuando no cabe [espacioXs].
  static const separacionMinimaTactil = 1.0;
  static const espacioSm = 8.0;
  static const espacioMd = 12.0;
  static const espacioLg = 16.0;
  static const espacioXl = 24.0;

  static const objetivoTactilMinimo = 48.0;

  /// Grosor del anillo de foco, que se dibuja por fuera del botón.
  static const anilloFoco = 3.0;
  static const altoBotonPrincipal = 56.0;
  static const altoCampo = 52.0;
  static const altoFilaTactil = 56.0;
  static const altoNavbarEscritorio = 88.0;
  static const anchoMaxDashboard = 1320.0;
  static const puntoQuiebreEscritorioCompacto = 1100.0;
  static const anchoRailCompacto = 80.0;
  static const anchoSidebarExpandido = 232.0;

  static const radioInterno = 8.0;
  static const radioBoton = 10.0;
  static const radioContenedor = 16.0;
  static const radioDestacado = 16.0;
  static const radioPastilla = 999.0;
}

const _familiaOswald = 'Oswald';
const _familiaPlusJakarta = 'PlusJakartaSans';
const _familiaJetBrainsMono = 'JetBrainsMono';
const _variacionOswaldSemiBold = <FontVariation>[FontVariation('wght', 600)];
const _familiaCuerpoFallback = <String>[
  'Plus Jakarta Sans',
  'Segoe UI Variable Text',
  'Segoe UI',
  'sans-serif',
];
const _cifrasTabulares = <FontFeature>[FontFeature.tabularFigures()];

/// Constructores tipográficos con jerarquía clara y cifras tabulares
/// obligatorias para montos, folios, asistencias, pesos y fechas.
abstract final class TipografiaDoyang {
  static TextStyle metadato({
    Color color = ColoresDoyang.tintaGrafito,
    FontWeight peso = FontWeight.w500,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.metadato,
        fontWeight: peso,
        color: color,
        height: 1.3,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle celda({
    Color color = ColoresDoyang.tintaPrincipal,
    FontWeight peso = FontWeight.w400,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.celda,
        fontWeight: peso,
        color: color,
        height: 1.35,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle etiqueta({
    Color color = ColoresDoyang.tintaGrafito,
    FontWeight peso = FontWeight.w600,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.celda,
        fontWeight: peso,
        color: color,
        height: 1.3,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle cuerpo({
    Color color = ColoresDoyang.tintaCinturonNegro,
    FontWeight peso = FontWeight.w400,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.cuerpo,
        fontWeight: peso,
        color: color,
        height: 1.4,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle subtituloSeccion({
    Color color = ColoresDoyang.tintaCinturonNegro,
    FontWeight peso = FontWeight.w700,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.subtitulo,
        fontWeight: peso,
        color: color,
        height: 1.25,
        letterSpacing: -0.1,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle boton({
    Color color = ColoresDoyang.papelDobok,
  }) =>
      TextStyle(
        fontFamily: _familiaPlusJakarta,
        fontFamilyFallback: _familiaCuerpoFallback,
        fontSize: EscalaTipograficaDoyang.celda,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.2,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle tituloSeccion({
    Color color = ColoresDoyang.tintaCinturonNegro,
  }) =>
      TextStyle(
        fontFamily: _familiaOswald,
        fontVariations: _variacionOswaldSemiBold,
        fontSize: EscalaTipograficaDoyang.seccion,
        color: color,
        height: 1.2,
        letterSpacing: 0.25,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle encabezadoPantalla({
    Color color = ColoresDoyang.tintaCinturonNegro,
  }) =>
      TextStyle(
        fontFamily: _familiaOswald,
        fontVariations: _variacionOswaldSemiBold,
        fontSize: EscalaTipograficaDoyang.encabezado,
        color: color,
        height: 1.15,
        letterSpacing: 0.25,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle cifraKpi({
    Color color = ColoresDoyang.tintaCinturonNegro,
  }) =>
      TextStyle(
        fontFamily: _familiaOswald,
        fontVariations: _variacionOswaldSemiBold,
        fontSize: EscalaTipograficaDoyang.cifraKpi,
        color: color,
        height: 1.1,
        letterSpacing: 0.2,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle granTotal({
    Color color = ColoresDoyang.tintaCinturonNegro,
  }) =>
      TextStyle(
        fontFamily: _familiaOswald,
        fontVariations: _variacionOswaldSemiBold,
        fontSize: EscalaTipograficaDoyang.granTotal,
        color: color,
        height: 1.08,
        letterSpacing: 0.2,
        fontFeatures: _cifrasTabulares,
      );

  static TextStyle marcadorPrincipal({
    Color color = ColoresDoyang.tintaCinturonNegro,
  }) =>
      TextStyle(
        fontFamily: _familiaOswald,
        fontVariations: _variacionOswaldSemiBold,
        fontSize: EscalaTipograficaDoyang.marcadorPrincipal,
        color: color,
        height: 1.05,
        letterSpacing: 0.2,
        fontFeatures: _cifrasTabulares,
      );

  /// Estilo monoespaciado tabular para cantidades de dinero.
  static TextStyle dinero({
    Color color = ColoresDoyang.tintaCinturonNegro,
    double tamano = EscalaTipograficaDoyang.cuerpo,
    FontWeight peso = FontWeight.w700,
  }) =>
      TextStyle(
        fontFamily: _familiaJetBrainsMono,
        fontFamilyFallback: const <String>[
          'JetBrains Mono',
          'Cascadia Mono',
          'Consolas',
          'monospace',
        ],
        fontSize: tamano,
        fontWeight: peso,
        color: color,
        height: 1.25,
        fontFeatures: _cifrasTabulares,
      );

  /// Estilo monoespaciado tabular exclusivo para el widget de ticket térmico
  /// y folios de caja (`docs/diseno.md` §5.3).
  static TextStyle ticketMonoespaciado({
    Color color = ColoresDoyang.tintaCinturonNegro,
    FontWeight peso = FontWeight.w500,
    bool compacto = false,
  }) =>
      TextStyle(
        fontFamily: _familiaJetBrainsMono,
        fontFamilyFallback: const <String>[
          'Cascadia Mono',
          'Consolas',
          'monospace',
        ],
        fontSize: compacto
            ? EscalaTipograficaDoyang.metadato
            : EscalaTipograficaDoyang.celda,
        fontWeight: peso,
        color: color,
        height: 1.28,
        fontFeatures: _cifrasTabulares,
      );
}

/// Variantes semánticas de botones para acciones confirmatorias, destructivas
/// y filtros sin contaminar widgets fuera de `lib/theme/`.
abstract final class EstilosBotonDoyang {
  static ButtonStyle confirmacionJade() => FilledButton.styleFrom(
        minimumSize: const Size(
          DimensionesDoyang.objetivoTactilMinimo,
          DimensionesDoyang.objetivoTactilMinimo,
        ),
        backgroundColor: ColoresDoyang.jadeAprobado,
        foregroundColor: ColoresDoyang.superficieTatami,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
        ),
        textStyle: TipografiaDoyang.boton(
          color: ColoresDoyang.superficieTatami,
        ),
      );

  static ButtonStyle destructivo() => OutlinedButton.styleFrom(
        minimumSize: const Size(
          DimensionesDoyang.objetivoTactilMinimo,
          DimensionesDoyang.objetivoTactilMinimo,
        ),
        foregroundColor: ColoresDoyang.selloHong,
        backgroundColor: ColoresDoyang.fondoHongSuave,
        side: const BorderSide(color: ColoresDoyang.selloHong, width: 1.1),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
        ),
        textStyle: TipografiaDoyang.boton(color: ColoresDoyang.selloHong),
      );

  static ButtonStyle pastillaSeleccion({
    required bool activo,
    required Color primario,
  }) =>
      activo
          ? FilledButton.styleFrom(
              minimumSize: const Size(
                DimensionesDoyang.objetivoTactilMinimo,
                DimensionesDoyang.objetivoTactilMinimo,
              ),
              backgroundColor: primario,
              foregroundColor: ColoresDoyang.superficieTatami,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioPastilla),
                ),
              ),
              textStyle: TipografiaDoyang.boton(
                color: ColoresDoyang.superficieTatami,
              ),
            )
          : OutlinedButton.styleFrom(
              minimumSize: const Size(
                DimensionesDoyang.objetivoTactilMinimo,
                DimensionesDoyang.objetivoTactilMinimo,
              ),
              foregroundColor: ColoresDoyang.tintaPrincipal,
              backgroundColor: ColoresDoyang.superficieTatami,
              side: const BorderSide(
                color: ColoresDoyang.bordeFuerte,
                width: 1.0,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioPastilla),
                ),
              ),
              textStyle: TipografiaDoyang.celda(peso: FontWeight.w600),
            );
}

/// `2027-03-20` → `20 mar 2027`. Si no es una fecha, la deja igual.
String fechaLegible(String iso) {
  const meses = <String>[
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];
  final limpio = iso.trim();
  final f = DateTime.tryParse(limpio);
  if (f == null) return iso;
  final d = limpio.length > 10 && f.isUtc ? f.toLocal() : f;
  return '${d.day} ${meses[d.month - 1]} ${d.year}';
}

/// Etiquetas legibles en español de México para enumeraciones del dominio,
/// evitando exponer `.name.toUpperCase()` crudo en la interfaz.
abstract final class EtiquetasDominioDoyang {
  static String metodoPago(MetodoPago metodo) {
    switch (metodo) {
      case MetodoPago.efectivo:
        return 'Efectivo';
      case MetodoPago.transferencia:
        return 'Transferencia SPEI';
      case MetodoPago.terminal:
        return 'Terminal TPV';
    }
  }

  static String modalidadTorneo(ModalidadTorneo modalidad) {
    switch (modalidad) {
      case ModalidadTorneo.kyorugi:
        return 'Combate (Kyorugi)';
      case ModalidadTorneo.poomsae:
        return 'Formas (Poomsae)';
      case ModalidadTorneo.ambas:
        return 'Kyorugi y Poomsae';
    }
  }

  static String medallaTorneo(MedallaTorneo medalla) {
    switch (medalla) {
      case MedallaTorneo.ninguna:
        return 'Sin presea';
      case MedallaTorneo.oro:
        return 'Oro';
      case MedallaTorneo.plata:
        return 'Plata';
      case MedallaTorneo.bronce:
        return 'Bronce';
      case MedallaTorneo.participacion:
        return 'Participación';
    }
  }
}

/// Construye el [ThemeData] de **Mi Doyang by Cupa** aplicando el color
/// primario personalizado de la academia con verificación de contraste WCAG AA.
ThemeData construirTemaDoyang({String colorPrimarioHex = '#1D58D8'}) {
  final primario = ColoresDoyang.primarioAcademiaAccesible(colorPrimarioHex);

  final esquema = ColorScheme(
    brightness: Brightness.light,
    primary: primario,
    onPrimary: ColoresDoyang.superficieTatami,
    secondary: ColoresDoyang.selloHong,
    onSecondary: ColoresDoyang.superficieTatami,
    error: ColoresDoyang.selloHong,
    onError: ColoresDoyang.superficieTatami,
    surface: ColoresDoyang.superficieTatami,
    onSurface: ColoresDoyang.tintaCinturonNegro,
    surfaceContainer: ColoresDoyang.papelDobok,
    surfaceContainerHigh: ColoresDoyang.esqueletoCarga,
    onSurfaceVariant: ColoresDoyang.tintaGrafito,
    outline: ColoresDoyang.bordePiedra,
  );

  return ThemeData(
    colorScheme: esquema,
    scaffoldBackgroundColor: ColoresDoyang.papelDobok,
    dividerColor: ColoresDoyang.bordePiedra,
    // Una línea en lugar del tinte gris que pone Material al desplazar.
    appBarTheme: const AppBarTheme(
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: ColoresDoyang.bordePiedra)),
    ),
    textTheme: TextTheme(
      displaySmall: TipografiaDoyang.marcadorPrincipal(),
      headlineLarge: TipografiaDoyang.granTotal(),
      headlineMedium: TipografiaDoyang.encabezadoPantalla(),
      titleLarge: TipografiaDoyang.tituloSeccion(),
      titleMedium: TipografiaDoyang.subtituloSeccion(),
      bodyLarge: TipografiaDoyang.cuerpo(),
      bodyMedium: TipografiaDoyang.celda(),
      labelLarge: TipografiaDoyang.boton(
        color: ColoresDoyang.tintaCinturonNegro,
      ),
      labelMedium: TipografiaDoyang.etiqueta(),
      labelSmall: TipografiaDoyang.metadato(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(
          DimensionesDoyang.objetivoTactilMinimo,
          DimensionesDoyang.altoBotonPrincipal,
        ),
        backgroundColor: primario,
        foregroundColor: ColoresDoyang.superficieTatami,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
        ),
        textStyle: TipografiaDoyang.boton(
          color: ColoresDoyang.superficieTatami,
        ),
      ),
    ),
    // Borde neutro en reposo: evita muros de botones azules y respeta el color white-label
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(
          DimensionesDoyang.objetivoTactilMinimo,
          DimensionesDoyang.objetivoTactilMinimo,
        ),
        foregroundColor: ColoresDoyang.tintaCinturonNegro,
        backgroundColor: ColoresDoyang.superficieTatami,
        side: const BorderSide(color: ColoresDoyang.bordeFuerte, width: 1.15),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
        ),
        textStyle: TipografiaDoyang.celda(
          color: ColoresDoyang.tintaCinturonNegro,
          peso: FontWeight.w600,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ColoresDoyang.superficieTatami,
      selectedColor: primario.withValues(alpha: 0.14),
      checkmarkColor: ColoresDoyang.tintaPrincipal,
      side: const BorderSide(color: ColoresDoyang.bordePiedra),
      labelStyle: TipografiaDoyang.celda(peso: FontWeight.w600),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioPastilla),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ColoresDoyang.superficieTatami,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      labelStyle: TipografiaDoyang.etiqueta(),
      hintStyle: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
      errorStyle: TipografiaDoyang.metadato(
        color: ColoresDoyang.selloHong,
        peso: FontWeight.w600,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        borderSide: BorderSide(color: ColoresDoyang.bordePiedra),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        borderSide: BorderSide(color: primario, width: 1.6),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        borderSide: BorderSide(color: ColoresDoyang.selloHong, width: 1.3),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        borderSide: BorderSide(color: ColoresDoyang.selloHong, width: 1.6),
      ),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        borderSide: BorderSide(color: ColoresDoyang.bordePiedra),
      ),
    ),
    cardTheme: const CardThemeData(
      color: ColoresDoyang.superficieTatami,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        side: BorderSide(color: ColoresDoyang.bordePiedra),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ColoresDoyang.superficieTatami,
      titleTextStyle: TipografiaDoyang.tituloSeccion(),
    ),
  );
}
