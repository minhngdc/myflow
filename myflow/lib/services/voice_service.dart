import 'dart:async';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Lỗi khi nghe, đã đổi sang câu tiếng Việt cho người dùng.
class VoiceFailure {
  const VoiceFailure(this.code, this.message, {this.needsCloud = false});
  final String code;
  final String message;

  /// Máy không có gói nhận giọng tiếng Việt ngoại tuyến: cần người dùng đồng ý cho đi qua dịch vụ của Google.
  final bool needsCloud;
}

/// Nói nhanh (V6, mục 10Q): nhận giọng tiếng Việt bằng SpeechRecognizer của Android.
/// Ưu tiên nhận trên máy (onDevice); nếu máy chưa có gói tiếng Việt ngoại tuyến thì app hỏi đồng ý một lần
/// trước khi âm thanh đi qua dịch vụ nhận giọng của Google. MyFlow không lưu và không gửi âm thanh;
/// chữ nhận được đi đúng đường của gõ nhanh (tô ngày giờ, hộp duyệt).
class VoiceService {
  VoiceService._();
  static final VoiceService instance = VoiceService._();

  final SpeechToText _stt = SpeechToText();
  bool _ready = false;
  String? _locale;
  void Function(VoiceFailure)? _onFailure;
  void Function(bool listening)? _onListening;

  bool get isListening => _stt.isListening;

  static const _offlineMissing = {'error_language_not_supported', 'error_language_unavailable'};

  Future<bool> init() async {
    if (_ready) return true;
    try {
      _ready = await _stt.initialize(
        onError: _handleError,
        onStatus: (s) => _onListening?.call(s == SpeechToText.listeningStatus),
        finalTimeout: const Duration(milliseconds: 1500),
      );
      if (_ready) {
        final locales = await _stt.locales();
        String? vi;
        for (final l in locales) {
          final id = l.localeId.toLowerCase().replaceAll('-', '_');
          if (id == 'vi_vn') {
            vi = l.localeId;
            break;
          }
          if (id.startsWith('vi')) vi ??= l.localeId;
        }
        _locale = vi ?? 'vi_VN';
      }
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  void _handleError(SpeechRecognitionError e) {
    final code = e.errorMsg;
    final f = switch (code) {
      _ when _offlineMissing.contains(code) =>
        const VoiceFailure('offline', 'Máy chưa có gói nhận giọng tiếng Việt ngoại tuyến.', needsCloud: true),
      'error_no_match' ||
      'error_speech_timeout' =>
        VoiceFailure(code, 'Chưa nghe rõ. Thử nói gần hơn, chậm hơn một chút.'),
      'error_audio_error' || 'error_audio' => VoiceFailure(code, 'Micro đang bận hoặc lỗi. Thử lại sau giây lát.'),
      'error_permission' ||
      'error_insufficient_permissions' =>
        VoiceFailure(code, 'Chưa có quyền micro. Mở Cài đặt điện thoại để cho phép.'),
      'error_network' ||
      'error_network_timeout' ||
      'error_server' ||
      'error_server_disconnected' =>
        VoiceFailure(code, 'Dịch vụ nhận giọng cần mạng nhưng đang không kết nối được.'),
      'error_busy' || 'error_too_many_requests' => VoiceFailure(code, 'Dịch vụ nhận giọng đang bận. Thử lại sau.'),
      _ => VoiceFailure(code, 'Không nhận được giọng nói ($code).'),
    };
    _onFailure?.call(f);
  }

  /// Bắt đầu nghe. [onDevice] = true: chỉ nhận trên máy, không có âm thanh nào rời máy.
  Future<bool> listen({
    required bool onDevice,
    required void Function(String words, bool isFinal) onResult,
    required void Function(VoiceFailure failure) onFailure,
    void Function(double level)? onLevel,
    void Function(bool listening)? onListening,
  }) async {
    if (!await init()) {
      onFailure(const VoiceFailure('unavailable',
          'Chưa có quyền micro hoặc máy không có dịch vụ nhận giọng. Bạn vẫn gõ được câu vào ô, hoặc dùng mic của bàn phím.'));
      return false;
    }
    _onFailure = onFailure;
    _onListening = onListening;
    try {
      await _stt.listen(
        onResult: (SpeechRecognitionResult r) => onResult(r.recognizedWords, r.finalResult),
        onSoundLevelChange: onLevel,
        listenOptions: SpeechListenOptions(
          localeId: _locale,
          onDevice: onDevice,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
      );
      return true;
    } catch (e) {
      onFailure(VoiceFailure('exception', 'Không bắt đầu nghe được: $e'));
      return false;
    }
  }

  Future<void> stop() async {
    if (_stt.isListening) await _stt.stop();
  }

  Future<void> cancel() async {
    if (_stt.isListening) await _stt.cancel();
  }
}
