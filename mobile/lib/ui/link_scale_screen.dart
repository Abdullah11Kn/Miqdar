import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app.dart';
import '../l10n/strings.dart';
import '../services/cloud_scale.dart';
import '../theme.dart';

/// Links this phone to a scale over the internet: scan the QR on the scale's touchscreen (Link a
/// Phone), or type its two values. Pops with the linked scale's name.
class LinkScaleScreen extends StatefulWidget {
  const LinkScaleScreen({super.key, this.initial, this.useCamera = true});

  /// A code that arrived another way (the iPhone Camera app opened a miqdar:// link): linked at once.
  final ScaleLinkCode? initial;

  /// False in tests, where there is no camera.
  final bool useCamera;

  @override
  State<LinkScaleScreen> createState() => _LinkScaleScreenState();
}

class _LinkScaleScreenState extends State<LinkScaleScreen> {
  MobileScannerController? _scanner;
  bool _busy = false;
  String? _error;
  String? _lastTried;

  @override
  void initState() {
    super.initState();
    if (widget.useCamera) _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
    final initial = widget.initial;
    if (initial != null) WidgetsBinding.instance.addPostFrameCallback((_) => _link(initial));
  }

  @override
  void dispose() {
    _scanner?.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy) return;
    for (final raw in capture.barcodes.map((b) => b.rawValue).whereType<String>()) {
      if (raw == _lastTried) return; // the same QR stays in view: try it once
      _lastTried = raw;
      final code = ScaleLinkCode.parse(raw);
      if (code != null) {
        _link(code);
      } else {
        setState(() => _error = S.of(context).tr(
              'That is not a Miqdar scale code. Tap Link a Phone on the scale and scan the code it shows.',
              'هذا ليس رمز ميزان مقدار. اضغط «Link a Phone» على الميزان وامسح الرمز الظاهر.',
            ));
      }
      return;
    }
  }

  Future<void> _link(ScaleLinkCode code) async {
    final s = S.of(context);
    final controller = MiqdarScope.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final claim = await controller.linkScale(code.scaleId, code.code);
      if (mounted) navigator.pop(claim.name);
    } on ScaleCloudException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lastTried = null;
        _error = switch (e.code) {
          'invalid_code' => s.tr(
              'This code has expired or was already used. The scale shows a new one: scan it again.',
              'انتهت صلاحية هذا الرمز أو استُخدم من قبل. يعرض الميزان رمزاً جديداً: امسحه مرة أخرى.',
            ),
          'network' => s.tr(
              'Could not reach Miqdar. Check this phone\'s internet connection and try again.',
              'تعذّر الوصول إلى مقدار. تحقّق من اتصال هذا الهاتف بالإنترنت وحاول مجدداً.',
            ),
          'unavailable' => s.tr(
              'Linking over the internet is not available in this build.',
              'الربط عبر الإنترنت غير متاح في هذه النسخة.',
            ),
          _ => s.tr('The scale could not be linked. Try again.', 'تعذّر ربط الميزان. حاول مجدداً.'),
        };
      });
    }
  }

  Future<void> _typeCode() async {
    final code = await showModalBottomSheet<ScaleLinkCode>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _TypeCodeSheet(),
    );
    if (code != null && mounted) await _link(code);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scanner = _scanner;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(s.tr('Link a Scale', 'ربط ميزان'))),
      body: Stack(
        alignment: Alignment.center,
        children: [
          if (scanner != null)
            MobileScanner(
              controller: scanner,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _CameraUnavailable(onType: _typeCode),
            )
          else
            _CameraUnavailable(onType: _typeCode),
          IgnorePointer(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(24),
              ),
              child: _busy
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : null,
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 32,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: MiqdarType.body.copyWith(color: const Color(0xFFFF8A80)),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    _busy
                        ? s.tr('Linking…', 'جارٍ الربط…')
                        : s.tr('On the scale, tap Link a Phone, then scan the code it shows. Works from any network.',
                            'على الميزان اضغط «Link a Phone» ثم امسح الرمز الظاهر. يعمل من أي شبكة.'),
                    textAlign: TextAlign.center,
                    style: MiqdarType.bodyStrong.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: _busy ? null : _typeCode,
                    child: Text(s.tr('Type the Code Instead', 'اكتب الرمز بدلاً من ذلك')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable({required this.onType});
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    // Above the scan frame, which stays in the middle of the screen.
    return Align(
      alignment: const Alignment(0, -0.8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          s.tr('The camera is not available here. Type the code the scale shows instead.',
              'الكاميرا غير متاحة هنا. اكتب الرمز الذي يعرضه الميزان بدلاً من ذلك.'),
          textAlign: TextAlign.center,
          style: MiqdarType.body.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}

/// The two values under the QR on the scale's Link a Phone screen.
class _TypeCodeSheet extends StatefulWidget {
  const _TypeCodeSheet();

  @override
  State<_TypeCodeSheet> createState() => _TypeCodeSheetState();
}

class _TypeCodeSheetState extends State<_TypeCodeSheet> {
  final _scale = TextEditingController();
  final _code = TextEditingController();
  bool _tried = false;

  @override
  void dispose() {
    _scale.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.mq;
    final parsed = ScaleLinkCode.typed(_scale.text, _code.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.tr('Type the Code', 'اكتب الرمز'), style: MiqdarType.titleSection.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Text(
            s.tr('Both are under the QR on the scale\'s Link a Phone screen.',
                'كلاهما تحت رمز QR في شاشة «Link a Phone» على الميزان.'),
            style: MiqdarType.body.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _scale,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: s.tr('Scale', 'الميزان'), hintText: 'miqdar-1'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: s.tr('Code', 'الرمز'),
              hintText: '3f9a2 c71b0',
              errorText: _tried && parsed == null
                  ? s.tr('Check both: the scale\'s name and its 10-character code.',
                      'تحقّق من الاثنين: اسم الميزان ورمزه المكوّن من 10 خانات.')
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () {
              // Read at the moment of the tap, not from the last drawing of the sheet.
              final code = ScaleLinkCode.typed(_scale.text, _code.text);
              if (code == null) {
                setState(() => _tried = true);
                return;
              }
              Navigator.of(context).pop(code);
            },
            child: Text(s.tr('Link', 'ربط')),
          ),
        ],
      ),
    );
  }
}
