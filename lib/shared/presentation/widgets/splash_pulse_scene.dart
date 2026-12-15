import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../ui/design_system/design_system.dart';

/// Escena de la carga, variante A «pulso» (maqueta `e01-splash-pulso`, etapa 26).
///
/// Todo lo de la variante vive aquí, para cambiarla por otra (órbita, latido) sin tocar la
/// pantalla: la textura del fondo y el indicador.
///  - Fondo: papel de electrocardiograma (cuadrícula fina cada 12 y marcada cada 60) que se
///    desvanece hacia el logo y hacia las orillas, dos manchas de color y grano.
///  - Indicador: un trazo de pulso que se recorre de izquierda a derecha con una luz en la
///    punta, como en un monitor; el logo late cuando la luz pasa por el pico.
///
/// Con [loading] en falso el trazo no se pinta y [below] ocupa su lugar (p. ej. «Sin
/// conexión»). Con «reducir movimiento» del sistema el trazo queda completo y quieto.
class SplashPulseScene extends StatefulWidget {
  const SplashPulseScene({super.key, required this.loading, this.below, this.semanticLabel});

  final bool loading;
  final Widget? below;
  final String? semanticLabel;

  @override
  State<SplashPulseScene> createState() => _SplashPulseSceneState();
}

const _cycle = Duration(milliseconds: 2200);

class _SplashPulseSceneState extends State<SplashPulseScene> with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: _cycle);
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  )..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SplashPulseScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _sync() {
    if (widget.loading && !_still) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final still = _still;
    final logo = AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) =>
          Transform.scale(scale: widget.loading && !still ? _beat(_pulse.value) : 1, child: child),
      child: const UiBrandMark(size: 76),
    );
    return Semantics(
      label: widget.semanticLabel,
      liveRegion: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: c.background),
          RepaintBoundary(child: CustomPaint(painter: _MonitorPaper(c))),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: FadeTransition(
                  opacity: CurvedAnimation(parent: _enter, curve: Curves.easeOut),
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.02),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: _enter, curve: Curves.easeOut)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        logo,
                        const SizedBox(height: 18),
                        Text(
                          'MediOps',
                          style: ui.text.screen.copyWith(
                            fontSize: 30,
                            letterSpacing: -0.5,
                            color: c.primary,
                          ),
                        ),
                        if (widget.loading) ...[
                          const SizedBox(height: 26),
                          ExcludeSemantics(
                            child: SizedBox(
                              width: 240,
                              height: 56,
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: _PulseTrace(progress: _pulse, colors: c, still: still),
                                ),
                              ),
                            ),
                          ),
                        ] else if (widget.below != null) ...[
                          const SizedBox(height: 30),
                          widget.below!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// El trazo de pulso: línea base, onda P, el pico (QRS) y la onda T, en 240 × 56.
Path _ecgPath({bool toPeak = false}) {
  final p = Path()
    ..moveTo(2, 34)
    ..lineTo(66, 34)
    ..cubicTo(70, 34, 72, 27, 77, 27)
    ..cubicTo(82, 27, 84, 34, 88, 34)
    ..lineTo(100, 34)
    ..lineTo(106, 40)
    ..lineTo(115, 6);
  if (toPeak) return p;
  return p
    ..lineTo(125, 50)
    ..lineTo(131, 34)
    ..lineTo(144, 34)
    ..cubicTo(150, 34, 153, 23, 160, 23)
    ..cubicTo(167, 23, 170, 34, 176, 34)
    ..lineTo(238, 34);
}

final _ecg = _ecgPath();
final _ecgMetric = _ecg.computeMetrics().first;

/// Dónde está el pico, como fracción del largo del trazo.
final _peakAt =
    _ecgPath(toPeak: true).computeMetrics().fold<double>(0, (a, m) => a + m.length) /
    _ecgMetric.length;

/// La luz recorre el trazo en el 80 % del ciclo; el resto, la pista queda sola.
const _travel = 0.8;

/// Largo del cometa, como fracción del trazo.
const _comet = 0.22;

/// Posición de la punta del cometa (0 → 1 + [_comet]) en el momento [t] del ciclo.
double _head(double t) => (t / _travel).clamp(0.0, 1.0) * (1 + _comet);

/// El logo crece un 6 % cuando la luz pasa por el pico y vuelve en seguida.
double _beat(double t) {
  final peak = _peakAt / (1 + _comet) * _travel;
  final d = (t - peak) / 0.07;
  if (d < -1 || d > 1.4) return 1;
  final x = d < 0 ? d + 1 : 1 - d / 1.4;
  return 1 + 0.06 * Curves.easeOut.transform(x.clamp(0.0, 1.0));
}

class _PulseTrace extends CustomPainter {
  _PulseTrace({required this.progress, required this.colors, required this.still})
    : super(repaint: progress);

  final Animation<double> progress;
  final UiColors colors;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final gradient = ui.Gradient.linear(Offset.zero, const Offset(240, 0), [
      colors.accentAlt,
      colors.primary,
    ]);
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (still) {
      canvas.drawPath(_ecg, stroke(2.5)..shader = gradient);
      return;
    }
    // Pista: el trazo completo, muy tenue.
    canvas.drawPath(_ecg, stroke(2)..color = colors.primary.withValues(alpha: 0.16));

    final t = progress.value;
    final head = _head(t);
    final len = _ecgMetric.length;
    final from = math.max(0.0, head - _comet) * len;
    final to = math.min(1.0, head) * len;
    if (to > from) {
      final segment = _ecgMetric.extractPath(from, to);
      canvas.drawPath(
        segment,
        stroke(7)
          ..shader = gradient
          ..color = Colors.white.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawPath(segment, stroke(2.6)..shader = gradient);
    }

    // La luz en la punta: aparece al empezar y se apaga al llegar al final.
    final opacity = head <= 1 ? (t / 0.04).clamp(0.0, 1.0) : (1 - (head - 1) / 0.1).clamp(0.0, 1.0);
    if (opacity <= 0) return;
    final tangent = _ecgMetric.getTangentForOffset(math.min(1.0, head) * len);
    if (tangent == null) return;
    final at = tangent.position;
    canvas.drawCircle(
      at,
      7,
      Paint()
        ..color = colors.primary.withValues(alpha: 0.55 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(at, 4.5, Paint()..color = colors.primary.withValues(alpha: opacity));
    canvas.drawCircle(at, 2.5, Paint()..color = colors.surface.withValues(alpha: opacity));
  }

  @override
  bool shouldRepaint(_PulseTrace old) => old.colors != colors || old.still != still;
}

/// Papel de electrocardiograma con dos manchas de color y grano.
class _MonitorPaper extends CustomPainter {
  _MonitorPaper(this.colors);

  final UiColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final side = size.shortestSide;

    // Dos manchas: arriba a la izquierda (primario) y abajo a la derecha (acento).
    void blob(Alignment at, Color color, double alpha) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: at,
            radius: 0.9,
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    blob(const Alignment(-0.76, -0.84), colors.primary, 0.16);
    blob(const Alignment(0.84, 0.92), colors.accentAlt, 0.14);

    // Cuadrícula, que se ve en un anillo: no compite con el logo ni llega a las orillas.
    canvas.saveLayer(rect, Paint());
    final fine = Paint()
      ..color = colors.primary.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = colors.primary.withValues(alpha: 0.11)
      ..strokeWidth = 1;
    final center = rect.center;
    // Las líneas marcadas pasan por el centro, como en la maqueta.
    double start(double c, double step) => c - (c / step).ceil() * step;
    for (var x = start(center.dx, 12); x <= size.width; x += 12) {
      final isMajor = ((x - center.dx) / 12).round() % 5 == 0;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), isMajor ? major : fine);
    }
    for (var y = start(center.dy, 12); y <= size.height; y += 12) {
      final isMajor = ((y - center.dy) / 12).round() % 5 == 0;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), isMajor ? major : fine);
    }
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = RadialGradient(
          radius: 0.5,
          colors: const [Color(0x00000000), Color(0xFF000000), Color(0x00000000)],
          stops: const [0.22, 0.62, 1],
          transform: _Ellipse(size.width * 0.75 / (side / 2), size.height * 0.6 / (side / 2)),
        ).createShader(rect),
    );
    canvas.restore();

    // Grano: oscurece un poco en claro y aclara un poco en oscuro.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ImageShader(_grain(), TileMode.repeated, TileMode.repeated, _identity)
        ..color = Colors.black.withValues(alpha: 0.045),
    );
  }

  @override
  bool shouldRepaint(_MonitorPaper old) => old.colors != colors;
}

final _identity = Matrix4.identity().storage;

/// Escala el degradado radial alrededor del centro para volverlo elipse.
class _Ellipse extends GradientTransform {
  const _Ellipse(this.sx, this.sy);

  final double sx;
  final double sy;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final c = bounds.center;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(sx, sy, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}

ui.Image? _grainImage;

/// Baldosa de 160 px de ruido gris translúcido; se hace una vez.
ui.Image _grain() {
  final cached = _grainImage;
  if (cached != null) return cached;
  const tile = 160.0;
  final random = math.Random(7);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final dark = <Offset>[];
  final light = <Offset>[];
  for (var i = 0; i < 3600; i++) {
    final p = Offset(random.nextDouble() * tile, random.nextDouble() * tile);
    (i.isEven ? dark : light).add(p);
  }
  canvas.drawPoints(
    ui.PointMode.points,
    dark,
    Paint()
      ..color = const Color(0xFF000000)
      ..strokeWidth = 1,
  );
  canvas.drawPoints(
    ui.PointMode.points,
    light,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 1,
  );
  return _grainImage = recorder.endRecording().toImageSync(tile.toInt(), tile.toInt());
}
