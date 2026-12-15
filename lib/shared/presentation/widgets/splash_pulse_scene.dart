import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../ui/design_system/design_system.dart';

/// Escena de la carga elegida en la etapa 26 (maqueta `e01-splash-lava`).
///
/// Todo lo de la escena vive aquí, para cambiarla sin tocar la pantalla:
///  - Fondo: manchas de color difuminadas que flotan como en una lámpara de lava, y grano.
///    Cada mancha suma tres movimientos con duraciones que no coinciden (horizontal, vertical
///    y forma), así que el recorrido no se ve repetido.
///  - Indicador: un trazo de pulso que se recorre de izquierda a derecha con una luz en la
///    punta, como en un monitor; el logo late cuando la luz pasa por el pico.
///
/// Con [loading] en falso el trazo no se pinta y [below] ocupa su lugar (p. ej. «Sin
/// conexión»); el fondo sigue moviéndose. Es un indicador de carga, así que se anima aunque
/// el sistema pida menos movimiento.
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

  /// Segundos desde que se abrió la carga: el reloj de la lámpara de lava.
  final _seconds = ValueNotifier<double>(0);
  late final _lava = createTicker((elapsed) {
    _seconds.value = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
  })..start();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SplashPulseScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.loading) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _lava.dispose();
    _seconds.dispose();
    _pulse.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final logo = AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) =>
          Transform.scale(scale: widget.loading ? _beat(_pulse.value) : 1, child: child),
      child: const UiBrandMark(size: 76),
    );
    return Semantics(
      label: widget.semanticLabel,
      liveRegion: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: c.background),
          RepaintBoundary(
            child: CustomPaint(
              painter: _LavaLamp(time: _seconds, colors: c),
            ),
          ),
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
                                  painter: _PulseTrace(progress: _pulse, colors: c),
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
  _PulseTrace({required this.progress, required this.colors}) : super(repaint: progress);

  final Animation<double> progress;
  final UiColors colors;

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
  bool shouldRepaint(_PulseTrace old) => old.colors != colors;
}

/// Una mancha de la lámpara de lava. [x] e [y] son su esquina, como fracción del ancho y del
/// alto; [size], como fracción del lado mayor. [dx], [dy] y [shape] son las duraciones (s) de
/// cada movimiento y [delay] adelanta los tres para que no arranquen juntos.
class _Blob {
  const _Blob(
    this.x,
    this.y,
    this.size,
    this.tone,
    this.alpha,
    this.dx,
    this.dy,
    this.shape,
    this.delay,
  );

  final double x, y, size;
  final Color Function(UiColors) tone;
  final double alpha, dx, dy, shape, delay;
}

final _blobs = [
  _Blob(-0.12, -0.08, 0.62, (c) => c.primary, 0.34, 23, 17, 13, 1),
  _Blob(0.40, 0.55, 0.58, (c) => c.accentAlt, 0.32, 19, 29, 11, 2),
  _Blob(0.48, -0.14, 0.44, (c) => c.success, 0.20, 31, 21, 17, 3),
  _Blob(-0.14, 0.50, 0.40, (c) => c.primary, 0.24, 27, 15, 19, 4),
];

/// Va y viene entre -1 y 1 cada [period] segundos, frenando en los extremos.
double _sway(double t, double period) {
  final phase = (t / period) % 2;
  final linear = phase < 1 ? phase : 2 - phase;
  return Curves.easeInOut.transform(linear) * 2 - 1;
}

/// Fondo de lámpara de lava: manchas de color difuminadas que flotan sin patrón, y grano.
class _LavaLamp extends CustomPainter {
  _LavaLamp({required this.time, required this.colors}) : super(repaint: time);

  final ValueListenable<double> time;
  final UiColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final t = time.value;
    final longest = size.longestSide;

    for (final b in _blobs) {
      final d = b.size * longest;
      // Mismo recorrido que la maqueta: ±32 % del tamaño a lo ancho y ±30 % a lo alto.
      final center = Offset(
        b.x * size.width + d / 2 + _sway(t + b.dx * 0.37 * b.delay, b.dx) * d * 0.32,
        b.y * size.height + d / 2 + _sway(t + b.dy * 0.61 * b.delay, b.dy) * d * 0.30,
      );
      // La forma respira (crece, se encoge) y se estira hacia un lado que va girando.
      final s = 2 * math.pi * ((t + b.shape * 0.23 * b.delay) / b.shape);
      final scale = 1 + 0.15 * math.sin(s) - 0.05 * math.cos(2 * s);
      final stretch = 1 + 0.12 * math.sin(s * 1.3);
      final color = b.tone(colors);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(0.7 * math.sin(s * 0.5))
        ..scale(scale * stretch, scale / stretch);
      final r = d / 2;
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: b.alpha),
              color.withValues(alpha: b.alpha * 0.4),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.6, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
      );
      canvas.restore();
    }

    // Grano: oscurece un poco en claro y aclara un poco en oscuro.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ImageShader(_grain(), TileMode.repeated, TileMode.repeated, _identity)
        ..color = Colors.black.withValues(alpha: 0.045),
    );
  }

  @override
  bool shouldRepaint(_LavaLamp old) => old.colors != colors || old.time != time;
}

final _identity = Matrix4.identity().storage;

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
