import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../services/api/api_client.dart';
import '../../state/account.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Đăng nhập và đăng ký tài khoản MyFlow (máy chủ FastAPI). Tài khoản dùng để sao lưu, đồng bộ và nhóm online;
/// lịch và việc trên máy vẫn dùng được khi không đăng nhập ("Dùng ngay, không cần tài khoản").
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.register = false, this.pushed = false});

  /// Mở sẵn ở thẻ Đăng ký.
  final bool register;

  /// Mở từ Cài đặt: xong thì quay lại, không có lối "dùng không cần tài khoản".
  final bool pushed;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> with TickerProviderStateMixin {
  late bool _register = widget.register;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  final _pass2Focus = FocusNode();
  bool _hide = true;
  bool _busy = false;
  bool _slow = false;
  String? _error;
  Map<String, String> _fieldErrors = {};
  Timer? _slowTimer;

  late final AnimationController _float =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _float.stop();
      _enter.value = 1;
    } else if (!_float.isAnimating) {
      _float.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    for (final c in [_name, _email, _pass, _pass2]) {
      c.dispose();
    }
    for (final f in [_emailFocus, _passFocus, _pass2Focus]) {
      f.dispose();
    }
    _float.dispose();
    _enter.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _switch(bool register) {
    if (_register == register) return;
    HapticFeedback.selectionClick();
    setState(() {
      _register = register;
      _error = null;
      _fieldErrors = {};
    });
  }

  static final _emailRx = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _fieldErrors = {};
    });
    if (!(_form.currentState?.validate() ?? false)) {
      _fail();
      return;
    }
    setState(() {
      _busy = true;
      _slow = false;
    });
    // Máy chủ miễn phí ngủ khi rảnh: chờ quá 5 giây thì nói rõ để người dùng không tưởng app treo.
    _slowTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _busy) setState(() => _slow = true);
    });
    final auth = ref.read(authProvider.notifier);
    try {
      if (_register) {
        await auth.register(_name.text, _email.text, _pass.text);
      } else {
        await auth.login(_email.text, _pass.text);
      }
      TextInput.finishAutofillContext();
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final name = ref.read(authProvider).user?.fullName ?? '';
      showFlowSnack(context, _register ? 'Chào mừng $name! Tài khoản đã sẵn sàng.' : 'Chào $name, đăng nhập xong.');
      if (widget.pushed) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _fieldErrors = e.fields;
      });
      _fail();
    } finally {
      _slowTimer?.cancel();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail() {
    HapticFeedback.heavyImpact();
    if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
  }

  Future<void> _guest() async {
    HapticFeedback.selectionClick();
    await ref.read(authProvider.notifier).continueAsGuest();
  }

  /// Độ mạnh mật khẩu 0–4 (độ dài, chữ hoa, số, ký tự đặc biệt).
  static int strength(String s) {
    if (s.isEmpty) return 0;
    var n = s.length >= 8 ? 1 : 0;
    if (s.length >= 12) n++;
    if (RegExp(r'[A-Z]').hasMatch(s) && RegExp(r'[a-z]').hasMatch(s)) n++;
    if (RegExp(r'\d').hasMatch(s)) n++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(s)) n++;
    return n.clamp(0, 4);
  }

  Animation<double> _iv(double a, double b) =>
      CurvedAnimation(parent: _enter, curve: Interval(a, b, curve: Curves.easeOutCubic));

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final hero = _iv(0, 0.6);
    final card = _iv(0.25, 1);
    return Scaffold(
      appBar: widget.pushed ? AppBar(title: const Text('Tài khoản MyFlow')) : null,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 36),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                FadeTransition(
                  opacity: hero,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, -0.08), end: Offset.zero).animate(hero),
                    child: _Hero(float: _float, register: _register),
                  ),
                ),
                const SizedBox(height: 18),
                FadeTransition(
                  opacity: card,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(card),
                    child: AnimatedBuilder(
                      animation: _shake,
                      builder: (_, child) => Transform.translate(
                        offset: Offset(math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value), 0),
                        child: child,
                      ),
                      child: _formCard(p),
                    ),
                  ),
                ),
                if (!widget.pushed) ...[
                  const SizedBox(height: 10),
                  FadeTransition(
                    opacity: card,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _guest,
                      icon: const Icon(LucideIcons.smartphone, size: 18),
                      label: const Text('Dùng ngay, không cần tài khoản'),
                    ),
                  ),
                ],
                FadeTransition(
                  opacity: card,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Text(
                      'Lịch và việc luôn nằm trên máy. Tài khoản chỉ dùng để sao lưu, đồng bộ khi bạn bật và tạo '
                      'nhóm online; ảnh nguồn và lịch riêng tư không bao giờ gửi đi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: flowBodyFont, fontSize: 12.5, height: 1.4, color: p.ink2),
                    ),
                  ),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }

  Widget _formCard(FlowPalette p) {
    final s = strength(_pass.text);
    final strengthTone = [Tone.neutral, Tone.alert, Tone.deadline, Tone.klass, Tone.group][s];
    final strengthText = ['', 'Yếu', 'Tạm được', 'Khá mạnh', 'Mạnh'][s];
    InputDecoration deco(String label, IconData icon, {String? field, Widget? suffix, String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, size: 19),
          suffixIcon: suffix,
          errorText: field == null ? null : _fieldErrors[field],
        );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), boxShadow: p.liftShadow),
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _ModeSwitch(register: _register, onChanged: _busy ? null : _switch),
                const SizedBox(height: 16),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _register
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            key: const ValueKey('auth-name'),
                            controller: _name,
                            enabled: !_busy,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            decoration: deco('Họ và tên', LucideIcons.userRound, field: 'full_name'),
                            validator: (v) => (v ?? '').trim().isEmpty ? 'Hãy nhập họ tên.' : null,
                            onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                TextFormField(
                  key: const ValueKey('auth-email'),
                  controller: _email,
                  focusNode: _emailFocus,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  decoration: deco('Email', LucideIcons.mail, field: 'email', hint: 'ban@example.com'),
                  validator: (v) => _emailRx.hasMatch((v ?? '').trim()) ? null : 'Email chưa đúng định dạng.',
                  onFieldSubmitted: (_) => _passFocus.requestFocus(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('auth-pass'),
                  controller: _pass,
                  focusNode: _passFocus,
                  enabled: !_busy,
                  obscureText: _hide,
                  textInputAction: _register ? TextInputAction.next : TextInputAction.done,
                  autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                  decoration: deco('Mật khẩu', LucideIcons.lockKeyhole,
                      field: 'password',
                      suffix: IconButton(
                        tooltip: _hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                        icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 19),
                        onPressed: () => setState(() => _hide = !_hide),
                      )),
                  onChanged: (_) => _register ? setState(() {}) : null,
                  validator: (v) => (v ?? '').length < 8 ? 'Mật khẩu cần ít nhất 8 ký tự.' : null,
                  onFieldSubmitted: (_) => _register ? _pass2Focus.requestFocus() : _submit(),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_register
                      ? const SizedBox(width: double.infinity)
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const SizedBox(height: 8),
                          Row(children: [
                            for (var i = 1; i <= 4; i++) ...[
                              Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: i <= s ? p.base(strengthTone) : p.surface3,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                              if (i < 4) const SizedBox(width: 4),
                            ],
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 64,
                              child: Text(strengthText,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w800, color: p.strong(strengthTone))),
                            ),
                          ]),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('auth-pass2'),
                            controller: _pass2,
                            focusNode: _pass2Focus,
                            enabled: !_busy,
                            obscureText: _hide,
                            textInputAction: TextInputAction.done,
                            decoration: deco('Nhập lại mật khẩu', LucideIcons.shieldCheck),
                            validator: (v) => !_register || v == _pass.text ? null : 'Hai mật khẩu chưa giống nhau.',
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ]),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _error == null || _fieldErrors.isNotEmpty
                      ? const SizedBox(width: double.infinity, height: 14)
                      : Padding(
                          key: ValueKey(_error),
                          padding: const EdgeInsets.only(top: 12),
                          child: NoteBox(icon: LucideIcons.circleAlert, tone: Tone.alert, child: Text(_error!)),
                        ),
                ),
                const SizedBox(height: 6),
                _SubmitButton(
                  busy: _busy,
                  label: _register ? 'Tạo tài khoản' : 'Đăng nhập',
                  onPressed: _submit,
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  child: _busy && _slow
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(children: [
                            if (MascotScope.of(context)) const KitSticker(Sticker.processing, size: 48),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Muted(
                                  'Máy chủ đang thức dậy sau khi nghỉ, lần đầu có thể mất tới một phút. '
                                  'Bạn chờ chút nhé.',
                                  size: 12.5),
                            ),
                          ]),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Phần đầu: logo, lời chào và bốn nhân vật N8 lơ lửng so le.
class _Hero extends StatelessWidget {
  const _Hero({required this.float, required this.register});
  final Animation<double> float;
  final bool register;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Column(children: [
      SizedBox(
        height: 116,
        child: AnimatedBuilder(
          animation: float,
          // Co theo bề ngang để không tràn trên máy màn hẹp.
          builder: (_, __) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < Kit.species.length; i++)
                Transform.translate(
                  offset: Offset(0, -7 * math.sin((float.value + i * 0.25) * math.pi)),
                  child: Transform.rotate(
                    angle: (i - 1.5) * 0.06,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: KitImage(Kit.portrait(Kit.species[i]), width: i == 1 || i == 2 ? 92 : 78, height: 104),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Image.asset('assets/images/logo_word.png', height: 30, excludeFromSemantics: true),
      const SizedBox(height: 8),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: Text(
          register ? 'Tạo tài khoản để sao lưu và hẹn nhóm' : 'Chào mừng bạn quay lại',
          key: ValueKey(register),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.ink),
        ),
      ),
    ]);
  }
}

/// Công tắc Đăng nhập / Đăng ký: viên nền trượt sang mục đang chọn.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.register, required this.onChanged});
  final bool register;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget tab(String label, bool value) => Expanded(
          child: Semantics(
            button: true,
            selected: register == value,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChanged == null ? null : () => onChanged!(value),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                        fontFamily: flowFont,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: register == value ? p.ink : p.ink3),
                    child: Text(label),
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16)),
      child: Stack(children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: register ? Alignment.centerRight : Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(12),
                boxShadow: p.cardShadow,
              ),
            ),
          ),
        ),
        Row(children: [tab('Đăng nhập', false), tab('Đăng ký', true)]),
      ]),
    );
  }
}

/// Nút chính có trạng thái đang gửi; nhấn thì lún nhẹ.
class _SubmitButton extends StatefulWidget {
  const _SubmitButton({required this.busy, required this.label, required this.onPressed});
  final bool busy;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<_SubmitButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 110),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: Brand.heroGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(color: p.base(Tone.klass).withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 7)),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('auth-submit'),
              borderRadius: BorderRadius.circular(18),
              onTap: widget.busy ? null : widget.onPressed,
              child: SizedBox(
                height: 54,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: widget.busy
                        ? const SizedBox(
                            key: ValueKey('busy'),
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                          )
                        : Text(widget.label,
                            key: ValueKey(widget.label),
                            style: const TextStyle(
                                fontFamily: flowFont, fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
