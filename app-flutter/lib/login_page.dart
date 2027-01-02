part of 'main.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Auth State & Gate (Frontend Gate — Pair with FastAPI Auth + HTTPS for Prod)
// ─────────────────────────────────────────────────────────────────────────────

class AuthState {
  final bool isSignedIn;
  final bool isDemoPreview;
  final String? guardianEmail;
  final String unitId;

  const AuthState({
    this.isSignedIn = false,
    this.isDemoPreview = false,
    this.guardianEmail,
    this.unitId = 'URJAA-UNIT-01',
  });
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  /// Returns an error string when sign-in cannot proceed, or `null` on success.
  /// Replace the stub below with a real `POST /auth/login` call on FastAPI
  /// (Argon2id/bcrypt password hash + HttpOnly cookie on web or secure token).
  Future<String?> attemptSignIn({
    required String email,
    required String password,
    required String unitId,
  }) async {
    final cleanEmail = email.trim();
    final cleanUnit =
        unitId.trim().isEmpty ? 'URJAA-UNIT-01' : unitId.trim().toUpperCase();

    if (cleanEmail.isEmpty ||
        !cleanEmail.contains('@') ||
        !cleanEmail.contains('.')) {
      return 'Enter a valid guardian email address.';
    }
    if (password.length < 8) {
      return 'Password must be at least 8 characters.';
    }

    // TODO: Wire to FastAPI once POST /auth/login exists:
    // final ok = await ref.read(apiServiceProvider).login(
    //   email: cleanEmail,
    //   password: password,
    //   unitId: cleanUnit,
    // );
    // if (ok) {
    //   state = AuthState(
    //     isSignedIn: true,
    //     isDemoPreview: false,
    //     guardianEmail: cleanEmail,
    //     unitId: cleanUnit,
    //   );
    //   return null;
    // }

    return 'Server auth endpoint (POST /auth/login) is not wired yet for '
        '$cleanUnit. Use Demo Preview below to inspect the app, or add '
        'backend auth before signing in with real credentials.';
  }

  /// Opens the dashboard locally as an unauthenticated preview session.
  void enterDemoPreview({required String unitId}) {
    final cleanUnit =
        unitId.trim().isEmpty ? 'URJAA-UNIT-01' : unitId.trim().toUpperCase();
    state = AuthState(
      isSignedIn: true,
      isDemoPreview: true,
      guardianEmail: null,
      unitId: cleanUnit,
    );
  }

  void signOut() {
    state = const AuthState();
    ref.invalidate(telemetryHistoryProvider);
  }
}

final authProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return AnimatedSwitcher(
      duration:
          disableAnim ? Duration.zero : const Duration(milliseconds: 340),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) {
        if (disableAnim) return child;
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1.0).animate(anim),
            child: child,
          ),
        );
      },
      child: auth.isSignedIn
          ? const HomeShell(key: ValueKey('shell'))
          : const LoginPage(key: ValueKey('login')),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Session Summary Card (Used in Settings so Mobile & Desktop Can Sign Out)
// ─────────────────────────────────────────────────────────────────────────────

class _SessionCard extends ConsumerWidget {
  const _SessionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final auth = ref.watch(authProvider);
    final isPreview = auth.isDemoPreview;
    final tone = isPreview ? p.warning : p.sage;

    return _SurfaceCard(
      bleedColor: tone,
      bleedIntensity: 0.55,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isPreview ? p.warningSoft : p.sageSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isPreview
                  ? Icons.visibility_outlined
                  : Icons.verified_user_outlined,
              size: 19,
              color: tone,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPreview
                      ? 'Demo Preview Session'
                      : (auth.guardianEmail ?? 'Guardian Session'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _ts(size: 14, weight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  isPreview
                      ? '${auth.unitId} · No auth token active'
                      : '${auth.unitId} · Signed in',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _ts(size: 12, color: p.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _TapScale(
            borderRadius: BorderRadius.circular(10),
            rippleColor: p.accent,
            onTap: () => ref.read(authProvider.notifier).signOut(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.divider),
              ),
              child: Text(
                isPreview ? 'Lock' : 'Sign out',
                style: _ts(size: 12.5, weight: FontWeight.w700, color: p.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Responsive Guardian Login Screen (Desktop Split Showcase + Mobile Single Card)
// ─────────────────────────────────────────────────────────────────────────────

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage>
    with SingleTickerProviderStateMixin {
  final _unitCtrl = TextEditingController(text: 'URJAA-UNIT-01');
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  late final TextEditingController _urlCtrl;

  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();

  late final AnimationController _shakeCtrl;

  bool _obscurePass = true;
  bool _showEndpoint = false;
  bool _submitting = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: ref.read(backendUrlProvider));
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void dispose() {
    _unitCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _urlCtrl.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _triggerShake() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _shakeCtrl.forward(from: 0.0);
    HapticFeedback.heavyImpact();
  }

  Future<void> _handleSignIn() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    final err = await ref.read(authProvider.notifier).attemptSignIn(
          email: _emailCtrl.text,
          password: _passCtrl.text,
          unitId: _unitCtrl.text,
        );

    if (!mounted) return;
    setState(() {
      _submitting = false;
      _errorMsg = err;
    });

    if (err != null) {
      _triggerShake();
    }
  }

  void _applyEndpoint() {
    ref.read(backendUrlProvider.notifier).setUrl(_urlCtrl.text);
    setState(() => _showEndpoint = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Backend URL set to ${ref.read(backendUrlProvider)}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final url = ref.watch(backendUrlProvider);
    final transport = _describeTransport(url, p);

    final topBar = Row(
      children: [
        _BrandAvatar(size: 40, palette: p),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'URJAA',
                style: _ts(
                  size: 16,
                  weight: FontWeight.w800,
                  color: p.ink,
                  letterSpacing: 0.4,
                ),
              ),
              Text(
                'Guardian Access',
                style: _ts(size: 11.5, color: p.inkMuted),
              ),
            ],
          ),
        ),
        _CircleIconButton(
          icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
          onTap: () => ref.read(themeModeProvider.notifier).toggle(),
        ),
      ],
    );

    final formCard = AnimatedBuilder(
      animation: _shakeCtrl,
      builder: (context, child) {
        final t = _shakeCtrl.value;
        final dx = t == 0.0 ? 0.0 : math.sin(t * math.pi * 6) * (1.0 - t) * 7.0;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: _SurfaceCard(
        bleedColor: _errorMsg != null ? p.danger : transport.color,
        bleedIntensity: _errorMsg != null ? 1.05 : 0.72,
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sign in to monitor',
                        style: _ts(
                          size: 21,
                          weight: FontWeight.w700,
                          color: p.ink,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Enter your guardian account linked to this safety kit.',
                        style: _ts(size: 13, color: p.inkMuted, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Honest dynamic transport pill (reads actual scheme of backend URL)
            _TapScale(
              borderRadius: BorderRadius.circular(12),
              pressedScale: 0.98,
              rippleColor: transport.color,
              onTap: () => setState(() => _showEndpoint = !_showEndpoint),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: transport.softBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: transport.color.withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(transport.icon, size: 16, color: transport.color),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        transport.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _ts(
                          size: 12,
                          weight: FontWeight.w600,
                          color: transport.color,
                        ),
                      ),
                    ),
                    Icon(
                      _showEndpoint
                          ? Icons.expand_less_rounded
                          : Icons.tune_rounded,
                      size: 16,
                      color: transport.color,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: ClipRect(
                child: _showEndpoint
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _urlCtrl,
                              style: _ts(
                                size: 13,
                                color: p.ink,
                                tabular: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'FastAPI Base URL',
                                hintText: 'https://your-domain.example',
                              ),
                              onSubmitted: (_) => _applyEndpoint(),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    url,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _ts(
                                      size: 11.5,
                                      color: p.inkFaint,
                                      tabular: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _TapScale(
                                  borderRadius: BorderRadius.circular(9),
                                  onTap: _applyEndpoint,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.surface,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(color: p.divider),
                                    ),
                                    child: Text(
                                      'Save URL',
                                      style: _ts(
                                        size: 12,
                                        weight: FontWeight.w700,
                                        color: p.ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 20),
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _unitCtrl,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.characters,
                    style: _ts(
                      size: 13.5,
                      weight: FontWeight.w600,
                      color: p.ink,
                      tabular: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Safety Unit ID',
                      prefixIcon: Icon(
                        Icons.memory_outlined,
                        size: 18,
                        color: p.inkMuted,
                      ),
                    ),
                    onSubmitted: (_) => _emailFocus.requestFocus(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailCtrl,
                    focusNode: _emailFocus,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    style: _ts(size: 13.5, color: p.ink),
                    decoration: InputDecoration(
                      labelText: 'Guardian Email',
                      hintText: 'parent@example.com',
                      prefixIcon: Icon(
                        Icons.mail_outline_rounded,
                        size: 18,
                        color: p.inkMuted,
                      ),
                    ),
                    onSubmitted: (_) => _passFocus.requestFocus(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    focusNode: _passFocus,
                    obscureText: _obscurePass,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    style: _ts(size: 13.5, color: p.ink),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: p.inkMuted,
                      ),
                      suffixIcon: _TapScale(
                        borderRadius: BorderRadius.circular(99),
                        pressedScale: 0.88,
                        onTap: () =>
                            setState(() => _obscurePass = !_obscurePass),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Icon(
                            _obscurePass
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                            color: p.inkMuted,
                          ),
                        ),
                      ),
                    ),
                    onSubmitted: (_) => _handleSignIn(),
                  ),
                ],
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: p.danger.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: p.danger,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        _errorMsg!,
                        style: _ts(
                          size: 12,
                          weight: FontWeight.w500,
                          color: p.danger,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _TapScale(
              borderRadius: BorderRadius.circular(13),
              hoverLift: true,
              rippleColor: Colors.white,
              onTap: _submitting ? null : _handleSignIn,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      p.accent,
                      Color.lerp(p.accent, p.heroTop, 0.16) ?? p.accent,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _submitting ? 'Checking...' : 'Sign In',
                      style: _ts(
                        size: 14,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Divider(color: p.divider)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or',
                    style: _ts(size: 11.5, color: p.inkFaint),
                  ),
                ),
                Expanded(child: Divider(color: p.divider)),
              ],
            ),
            const SizedBox(height: 14),
            _TapScale(
              borderRadius: BorderRadius.circular(13),
              rippleColor: p.sage,
              onTap: () => ref
                  .read(authProvider.notifier)
                  .enterDemoPreview(unitId: _unitCtrl.text),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12.5),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: p.divider),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      size: 18,
                      color: p.ink,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Enter Demo Preview',
                      style: _ts(
                        size: 13,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Demo Preview opens the console locally without an auth token.',
              textAlign: TextAlign.center,
              style: _ts(size: 11.5, color: p.inkFaint),
            ),
          ],
        ),
      ),
    );

    final securityPanel = _LoginSecurityPanel(
      palette: p,
      transport: transport,
      endpoint: url,
    );

    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 860;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 32 : 20,
                  vertical: 22,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 980 : 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StaggerIn(order: 0, child: topBar),
                      SizedBox(height: isWide ? 28 : 22),
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: _StaggerIn(order: 1, child: securityPanel),
                            ),
                            const SizedBox(width: 26),
                            Expanded(
                              flex: 5,
                              child: _StaggerIn(order: 2, child: formCard),
                            ),
                          ],
                        )
                      else ...[
                        _StaggerIn(order: 1, child: formCard),
                        const SizedBox(height: 16),
                        _StaggerIn(order: 2, child: securityPanel),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TransportStatus {
  final String label;
  final String detail;
  final IconData icon;
  final Color color;
  final Color softBg;

  const _TransportStatus({
    required this.label,
    required this.detail,
    required this.icon,
    required this.color,
    required this.softBg,
  });
}

_TransportStatus _describeTransport(String rawUrl, _Pal p) {
  final uri = Uri.tryParse(rawUrl.trim());
  final scheme = uri?.scheme.toLowerCase() ?? '';
  final host = uri?.host.toLowerCase() ?? '';

  if (scheme == 'https') {
    return _TransportStatus(
      label: 'TLS configured (HTTPS)',
      detail: 'Traffic uses HTTPS/WSS when the server cert is valid.',
      icon: Icons.lock_outline_rounded,
      color: p.sage,
      softBg: p.sageSoft,
    );
  }
  if (scheme == 'http' && (host == 'localhost' || host == '127.0.0.1')) {
    return _TransportStatus(
      label: 'Local dev (HTTP · unencrypted)',
      detail: 'Expected on localhost. Switch to HTTPS before remote use.',
      icon: Icons.lock_open_rounded,
      color: p.warning,
      softBg: p.warningSoft,
    );
  }
  return _TransportStatus(
    label: 'Unencrypted HTTP endpoint',
    detail: 'Use HTTPS before transmitting credentials or GPS externally.',
    icon: Icons.warning_amber_rounded,
    color: p.danger,
    softBg: p.dangerSoft,
  );
}

class _LoginSecurityPanel extends StatelessWidget {
  final _Pal palette;
  final _TransportStatus transport;
  final String endpoint;

  const _LoginSecurityPanel({
    required this.palette,
    required this.transport,
    required this.endpoint,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rows = <(String, String, Color)>[
      (
        'Transport',
        transport.label,
        transport.color,
      ),
      (
        'Server Auth',
        'Pending /auth/login on FastAPI',
        const Color(0xFFF0B44C),
      ),
      (
        'Session Storage',
        'In-memory only (clears on refresh)',
        const Color(0xFF9AA4B2),
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.heroTop, p.heroBottom],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: p.isDark ? 0.09 : 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.48 : 0.18),
            blurRadius: 28,
            spreadRadius: -4,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: CustomPaint(
          painter: _HeroBackdropPainter(
            primaryBleed: const Color(0xFFDF6440),
            secondaryBleed: const Color(0xFF4CA47E),
            primaryAlpha: p.isDark ? 0.24 : 0.20,
            secondaryAlpha: 0.12,
          ),
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        size: 19,
                        color: p.heroInk.withValues(alpha: 0.90),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 36,
                      height: 22,
                      child: CustomPaint(
                        painter: _InterlockingRingsPainter(
                          leftColor: const Color(0xFFDF6440),
                          rightColor: const Color(0xFF4CA47E),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  'Real security starts\nat the backend.',
                  style: _ts(
                    size: 26,
                    weight: FontWeight.w700,
                    color: p.heroInk,
                    letterSpacing: -0.6,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'This screen gates the UI, while real encryption requires '
                  'HTTPS/WSS transport, hashed passwords, and authenticated '
                  'FastAPI & wearable node tokens.',
                  style: _ts(
                    size: 13,
                    color: p.heroMuted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  height: 1,
                  color: p.heroDivider,
                ),
                const SizedBox(height: 18),
                for (int i = 0; i < rows.length; i++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: _PulseDot(
                          color: rows[i].$3,
                          animate: false,
                          size: 7,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[i].$1,
                              style: _ts(
                                size: 11,
                                weight: FontWeight.w600,
                                color: p.heroMuted,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              rows[i].$2,
                              style: _ts(
                                size: 13,
                                weight: FontWeight.w600,
                                color: p.heroInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (i != rows.length - 1) const SizedBox(height: 13),
                ],
                const SizedBox(height: 20),
                Text(
                  'Endpoint: $endpoint',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _ts(
                    size: 11,
                    color: p.heroMuted.withValues(alpha: 0.78),
                    tabular: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
