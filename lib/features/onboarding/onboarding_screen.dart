import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:hive/hive.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../auth/auth_cubit.dart';
import 'onboarding_pages.dart';
import 'onboarding_screen_tv.dart';

/// First-run flag, stored in the shared 'app_prefs' Hive box (opened during
/// [initDependencies]). True once the user has completed onboarding.
bool isOnboarded() {
  if (!Hive.isBoxOpen(ActiveSourceCubit.boxName)) return false;
  return Hive.box(
        ActiveSourceCubit.boxName,
      ).get('onboarded', defaultValue: false)
      as bool;
}

Future<void> _markOnboarded() =>
    Hive.box(ActiveSourceCubit.boxName).put('onboarded', true);

// ─────────────────────────────────────────────────────────────────────────────
// Splash — shown while initDependencies() runs.
// ─────────────────────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

/// Launch animation: a katana slash cuts the screen on a diagonal, the two
/// halves part with a red glow, and the AstralTV wordmark is written across
/// the cut before the seam closes. One controller, one light painter and no
/// blur filters, so it stays smooth on weak phones. Once it finishes the
/// controller stops and nothing repaints while boot keeps running.
class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _wordmark = 'assets/icon/wordmark.png';
  static const _wordmarkAspect = 581 / 115;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage(_wordmark), context);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _seg(double t, double a, double b, [Curve curve = Curves.linear]) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    return curve.transform((t - a) / (b - a));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, box.maxHeight);
          final line = _SlashLine(size);
          final wmW = math.min(size.width * 0.74, 440.0);
          final wmH = wmW / _wordmarkAspect;
          final upperClip = _HalfClipper(line, true);
          final lowerClip = _HalfClipper(line, false);
          return RepaintBoundary(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value;
                final slash = _seg(t, 0.0, 0.2, Curves.easeOutCubic);
                final open = _seg(t, 0.18, 0.34, Curves.easeOut);
                final close = _seg(t, 0.55, 0.85, Curves.easeInOut);
                final gap = open * (1 - close);
                final write = _seg(t, 0.30, 0.78, Curves.easeInOutCubic);
                final fade = 1 - _seg(t, 0.82, 1.0);
                final off = gap * 8.0;

                Widget half(CustomClipper<Path> clip, Offset dir) {
                  return Transform.translate(
                    offset: dir * off,
                    child: ClipPath(
                      clipper: clip,
                      child: Center(
                        child: SizedBox(
                          width: wmW,
                          height: wmH,
                          child: ClipRect(
                            clipper: _RevealClipper(write),
                            child: Image.asset(
                              _wordmark,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (write > 0) ...[
                      half(upperClip, line.nUp),
                      half(lowerClip, -line.nUp),
                    ],
                    CustomPaint(
                      painter: _SlashPainter(line, slash, gap, fade),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Diagonal cut across the screen, rising to the right.
class _SlashLine {
  _SlashLine(Size s)
    : p0 = Offset(-s.width * 0.06, s.height * 0.62),
      p1 = Offset(s.width * 1.06, s.height * 0.36) {
    final d = p1 - p0;
    u = d / d.distance;
    nUp = Offset(u.dy, -u.dx);
  }

  final Offset p0;
  final Offset p1;
  late final Offset u;

  /// Unit normal pointing to the upper side of the cut.
  late final Offset nUp;
}

class _HalfClipper extends CustomClipper<Path> {
  _HalfClipper(this.line, this.upper);
  final _SlashLine line;
  final bool upper;

  @override
  Path getClip(Size size) {
    final n = upper ? line.nUp : -line.nUp;
    const big = 4000.0;
    final a = line.p0 - line.u * big;
    final b = line.p1 + line.u * big;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(b.dx + n.dx * big, b.dy + n.dy * big)
      ..lineTo(a.dx + n.dx * big, a.dy + n.dy * big)
      ..close();
  }

  @override
  bool shouldReclip(_HalfClipper old) =>
      old.upper != upper || old.line.p0 != line.p0 || old.line.p1 != line.p1;
}

class _RevealClipper extends CustomClipper<Rect> {
  _RevealClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_RevealClipper old) => old.fraction != fraction;
}

class _SlashPainter extends CustomPainter {
  _SlashPainter(this.line, this.slash, this.gap, this.fade);
  final _SlashLine line;
  final double slash;
  final double gap;
  final double fade;

  static const _red = Color(0xFFFF2B3A);

  @override
  void paint(Canvas canvas, Size size) {
    if (slash <= 0 || fade <= 0) return;
    final head = Offset.lerp(line.p0, line.p1, slash)!;

    // Light spilling out of the opened cut.
    if (gap > 0) {
      final g = gap * 9.0;
      final n = line.nUp * g;
      final strip = Path()
        ..moveTo(line.p0.dx + n.dx, line.p0.dy + n.dy)
        ..lineTo(head.dx + n.dx, head.dy + n.dy)
        ..lineTo(head.dx - n.dx, head.dy - n.dy)
        ..lineTo(line.p0.dx - n.dx, line.p0.dy - n.dy)
        ..close();
      canvas.drawPath(
        strip,
        Paint()..color = _red.withValues(alpha: 0.85 * fade),
      );
    }

    Paint stroke(double w, Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = c;

    canvas.drawLine(
      line.p0,
      head,
      stroke(10 + gap * 14, _red.withValues(alpha: 0.28 * fade)),
    );
    canvas.drawLine(
      line.p0,
      head,
      stroke(4 + gap * 6, _red.withValues(alpha: 0.8 * fade)),
    );
    canvas.drawLine(
      line.p0,
      head,
      stroke(2, Colors.white.withValues(alpha: fade)),
    );
    if (slash < 1) {
      canvas.drawCircle(
        head,
        6,
        Paint()..color = Colors.white.withValues(alpha: 1 - slash),
      );
    }
  }

  @override
  bool shouldRepaint(_SlashPainter old) =>
      old.slash != slash || old.gap != gap || old.fade != fade;
}

// ─────────────────────────────────────────────────────────────────────────────
// Onboarding — first launch. A short logo moment, then the account screen
// (sign in, sign up, or continue without an account), then the profile
// picker and the app via [onDone]. Nothing here downloads or installs anything.
// ─────────────────────────────────────────────────────────────────────────────

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.replay = false,
  });

  /// Called once setup completes — the boot gate then shows the profile
  /// picker and the app.
  final VoidCallback onDone;

  /// Opened from Settings → How it works: runs the same screens again.
  final bool replay;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _introDone = false;
  bool _finished = false;
  Timer? _introTimer;
  List<String> _posters = const [];

  /// The account screen only appears when sign-in exists and nobody is signed
  /// in already (or when replaying from Settings).
  bool get _needsAccount =>
      sl.isRegistered<AuthCubit>() &&
      (widget.replay || !sl<AuthCubit>().state.isLoggedIn);

  @override
  void initState() {
    super.initState();
    unawaited(
      fetchOnboardingPosters().then((p) {
        if (mounted && p.isNotEmpty) setState(() => _posters = p);
      }),
    );
    // A short logo moment, then the account screen (or straight on when
    // there's nothing to ask).
    _introTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      if (_needsAccount) {
        setState(() => _introDone = true);
      } else {
        _complete();
      }
    });
  }

  @override
  void dispose() {
    _introTimer?.cancel();
    super.dispose();
  }

  /// Marks onboarding done and hands over. Runs once, however it's reached
  /// (guest button, sign-in or sign-up).
  Future<void> _complete() async {
    if (_finished) return;
    _finished = true;
    // A failed write must never trap someone here: worst case they see
    // onboarding once more on the next launch.
    try {
      await _markOnboarded();
    } catch (e) {
      debugPrint('[onboarding] could not save the done flag: $e');
    }
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    if (sl<AppMode>().isTv) return OnboardingScreenTv(onDone: widget.onDone);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: OnbPosterWall(posters: _posters, animate: !_introDone),
          ),
          // Dims the wall behind the form. A plain colour overlay, not an
          // Opacity layer, so the huge wall isn't rendered off-screen.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                color: AppColors.bg.withValues(alpha: _introDone ? 0.75 : 0.15),
              ),
            ),
          ),
          // Soft edges: posters dissolve into the background all round.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.25),
                    radius: 1.0,
                    colors: [
                      Colors.transparent,
                      AppColors.bg.withValues(alpha: 0.55),
                      AppColors.bg.withValues(alpha: 0.95),
                    ],
                    stops: const [0.35, 0.75, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.bg.withValues(alpha: 0.2),
                    AppColors.bg.withValues(alpha: 0.78),
                    AppColors.bg,
                  ],
                  stops: const [0, 0.45, 0.78],
                ),
              ),
            ),
          ),
          SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              // Fill the screen: the default layout sizes the stack to its
              // child, which pinned the intro to a narrow strip on the left.
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: _introDone
                  ? OnbAccountPage(
                      key: const ValueKey('account'),
                      active: true,
                      onNext: _complete,
                    )
                  : const OnbBrandPage(key: ValueKey('intro'), active: true),
            ),
          ),
        ],
      ),
    );
  }
}
