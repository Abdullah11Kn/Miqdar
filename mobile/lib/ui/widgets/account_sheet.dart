import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart' show AppleLogoPainter;

import '../../l10n/strings.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../motion.dart';

/// Sign Up and Log In on Welcome. Apple signs in for real, through Supabase. Google is not built
/// yet, so it leads to a notice that says so, with the ways to start that do work.
class AccountSheet extends StatefulWidget {
  const AccountSheet({
    super.key,
    required this.signUp,
    required this.appleAvailable,
    required this.onApple,
    required this.onSignedIn,
    required this.onContinueWithoutAccount,
  });

  /// Sign Up (true) or Log In (false); only the title differs.
  final bool signUp;

  /// False in a build without the account settings, or on a device without Sign in with Apple.
  final bool appleAvailable;

  /// Runs Sign in with Apple: true when signed in, false when the person cancelled Apple's
  /// sheet. Throws [AccountException] when it fails.
  final Future<bool> Function() onApple;
  final VoidCallback onSignedIn;
  final VoidCallback onContinueWithoutAccount;

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  bool _googleNotice = false;
  bool _busy = false;
  String? _error;

  Future<void> _apple() async {
    final s = S.of(context);
    if (!widget.appleAvailable) {
      setState(() => _error = s.tr(
            'Sign in with Apple is not available in this build.',
            'تسجيل الدخول عبر Apple غير متاح في هذه النسخة.',
          ));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await widget.onApple();
      if (!mounted) return;
      setState(() => _busy = false);
      if (signedIn) widget.onSignedIn();
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (e.code) {
          'network' => s.tr(
              'Could not reach Miqdar. Check the internet connection and try again.',
              'تعذّر الوصول إلى مقدار. تحقّق من الاتصال بالإنترنت وحاول مجددًا.',
            ),
          'unavailable' => s.tr(
              'Sign in with Apple is not available on this device.',
              'تسجيل الدخول عبر Apple غير متاح على هذا الجهاز.',
            ),
          _ => s.tr('Sign in with Apple did not finish. Try again.', 'لم يكتمل تسجيل الدخول عبر Apple. حاول مجددًا.'),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.mq;
    final duration = MiqdarMotion.reduced(context) ? Duration.zero : MiqdarMotion.quick;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: AnimatedSize(
          duration: duration,
          curve: MiqdarMotion.settle,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: MiqdarMotion.settle,
            switchOutCurve: Curves.easeOut,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, if (current != null) current],
            ),
            child: KeyedSubtree(
              key: ValueKey(_googleNotice),
              child: _googleNotice ? _notice(s, c) : _choose(s, c),
            ),
          ),
        ),
      ),
    );
  }

  Widget _choose(S s, MiqdarTokens c) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.signUp
                ? s.tr('Create your account', 'أنشئ حسابك')
                : s.tr('Log in to Miqdar', 'سجّل الدخول إلى مقدار'),
            style: MiqdarType.titleSection.copyWith(color: c.ink),
          ),
          const SizedBox(height: 24),
          _ProviderButton(
            label: s.tr('Continue with Apple', 'المتابعة باستخدام Apple'),
            background: c.ink,
            foreground: c.bg,
            logo: _busy
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: c.bg),
                  )
                : SizedBox(
                    width: 16,
                    height: 20,
                    child: CustomPaint(painter: AppleLogoPainter(color: c.bg)),
                  ),
            onPressed: _busy ? null : _apple,
          ),
          const SizedBox(height: 12),
          _ProviderButton(
            label: s.tr('Continue with Google', 'المتابعة باستخدام Google'),
            background: Colors.transparent,
            foreground: c.ink,
            border: c.inkMuted,
            logo: SvgPicture.string(_googleG, width: 20, height: 20),
            onPressed: _busy ? null : () => setState(() => _googleNotice = true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: MiqdarType.body.copyWith(color: c.danger)),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Divider(color: c.border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(s.tr('or', 'أو'), style: MiqdarType.caption.copyWith(color: c.inkMuted)),
              ),
              Expanded(child: Divider(color: c.border)),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.ink, minimumSize: const Size.fromHeight(48)),
            onPressed: _busy ? null : widget.onContinueWithoutAccount,
            child: Text(s.tr('Continue without an account', 'المتابعة دون حساب')),
          ),
        ],
      );

  Widget _notice(S s, MiqdarTokens c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: c.surfaceSunken, shape: BoxShape.circle),
              child: Icon(MiqdarIcons.phoneIphone, color: c.ink, size: 24),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: c.inkMuted))),
              child: Text(
                s.tr('TestFlight beta', 'نسخة TestFlight التجريبية'),
                style: MiqdarType.label.copyWith(color: c.ink),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          s.tr('Google sign-in is coming', 'تسجيل الدخول عبر Google قادم'),
          style: MiqdarType.titleSection.copyWith(color: c.ink),
        ),
        const SizedBox(height: 8),
        Text(
          s.tr(
            'Google sign-in opens when Miqdar arrives on the App Store. During the TestFlight beta, sign in with Apple or continue without an account. Either way, your diary stays on this phone.',
            'تسجيل الدخول عبر Google سيُتاح عند وصول مقدار إلى App Store. خلال النسخة التجريبية على TestFlight سجّل الدخول عبر Apple أو تابع دون حساب، وفي الحالتين تبقى مذكرتك على هذا الهاتف.',
          ),
          style: MiqdarType.body.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: () => setState(() => _googleNotice = false),
          child: Text(s.tr('Back', 'رجوع')),
        ),
        const SizedBox(height: 8),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.ink, minimumSize: const Size.fromHeight(48)),
          onPressed: widget.onContinueWithoutAccount,
          child: Text(s.tr('Continue without an account', 'المتابعة دون حساب')),
        ),
      ],
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    required this.label,
    required this.logo,
    required this.background,
    required this.foreground,
    required this.onPressed,
    this.border,
  });

  final String label;
  final Widget logo;
  final Color background;
  final Color foreground;
  final Color? border;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background,
          disabledForegroundColor: foreground,
          minimumSize: const Size.fromHeight(56),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: StadiumBorder(side: border == null ? BorderSide.none : BorderSide(color: border!)),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: 20, height: 20, child: Center(child: logo)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: MiqdarType.button.copyWith(fontSize: 17, color: foreground),
              ),
            ),
          ],
        ),
      );
}

/// Google's four-colour G, drawn at any size.
const _googleG = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
<path fill="#FBBC05" d="M43.611,20.083H42V20H24v8h11.303c-1.649,4.657-6.08,8-11.303,8c-6.627,0-12-5.373-12-12c0-6.627,5.373-12,12-12c3.059,0,5.842,1.154,7.961,3.039l5.657-5.657C34.046,6.053,29.268,4,24,4C12.955,4,4,12.955,4,24c0,11.045,8.955,20,20,20c11.045,0,20-8.955,20-20C44,22.659,43.862,21.35,43.611,20.083z"/>
<path fill="#EA4335" d="M6.306,14.691l6.571,4.819C14.655,15.108,18.961,12,24,12c3.059,0,5.842,1.154,7.961,3.039l5.657-5.657C34.046,6.053,29.268,4,24,4C16.318,4,9.656,8.337,6.306,14.691z"/>
<path fill="#34A853" d="M24,44c5.166,0,9.86-1.977,13.409-5.192l-6.19-5.238C29.211,35.091,26.715,36,24,36c-5.202,0-9.619-3.317-11.283-7.946l-6.522,5.025C9.505,39.556,16.227,44,24,44z"/>
<path fill="#4285F4" d="M43.611,20.083H42V20H24v8h11.303c-0.792,2.237-2.231,4.166-4.087,5.571c0.001-0.001,0.002-0.001,0.003-0.002l6.19,5.238C36.971,39.205,44,34,44,24C44,22.659,43.862,21.35,43.611,20.083z"/>
</svg>
''';
