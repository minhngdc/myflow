import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hồ sơ người dùng (F3). Cùng một bộ máy cho mọi người; hồ sơ chỉ đổi
/// nguồn mặc định, từ ngữ và những trụ hiện ra trước.
class Profile {
  const Profile({
    required this.id,
    required this.label,
    required this.icon,
    required this.blurb,
    required this.defaultSource,
    required this.unit,
    required this.session,
    required this.place,
    required this.pillars,
    required this.emptyMessage,
    required this.emptyAction,
    required this.usesShifts,
    required this.usesPhoneCalendar,
  });

  final String id;
  final String label;
  final IconData icon;
  final String blurb;
  final String defaultSource;

  /// "tiết" / "ca" / "giờ".
  final String unit;

  /// "buổi học" / "ca làm" / "cuộc hẹn".
  final String session;

  /// "phòng" / "chi nhánh".
  final String place;
  final String pillars;
  final String emptyMessage;
  final String emptyAction;
  final bool usesShifts;
  final bool usesPhoneCalendar;

  String get terms => '$unit · $session';

  static const student = Profile(
    id: 'student',
    label: 'Sinh viên',
    icon: LucideIcons.graduationCap,
    blurb: 'Thời khoá biểu, lịch thi, hạn nộp',
    defaultSource: 'Thời khoá biểu',
    unit: 'tiết',
    session: 'buổi học',
    place: 'phòng',
    pillars: 'Mọi tính năng',
    emptyMessage: 'Lịch đang trống. Chia sẻ ảnh thời khoá biểu để MyFlow xếp cả học kỳ.',
    emptyAction: 'Chọn ảnh thời khoá biểu',
    usesShifts: false,
    usesPhoneCalendar: false,
  );

  static const learnerWorker = Profile(
    id: 'learner_worker',
    label: 'Vừa học vừa làm',
    icon: LucideIcons.briefcase,
    blurb: 'Lịch học tối, cuối tuần và lịch công việc',
    defaultSource: 'TKB tối + lịch công việc',
    unit: 'tiết',
    session: 'buổi học',
    place: 'phòng',
    pillars: 'Chụp lịch, Hẹn nhóm, Kịp hạn',
    emptyMessage: 'Chưa có lịch. Chọn ảnh thời khoá biểu hoặc bảng ca để bắt đầu.',
    emptyAction: 'Chọn ảnh thời khoá biểu',
    usesShifts: true,
    usesPhoneCalendar: true,
  );

  static const shiftWorker = Profile(
    id: 'shift_worker',
    label: 'Đi làm theo ca',
    icon: LucideIcons.coffee,
    blurb: 'Bảng ca do quản lý gửi qua nhóm chat',
    defaultSource: 'Bảng ca',
    unit: 'ca',
    session: 'ca làm',
    place: 'chi nhánh',
    pillars: 'Bảng ca, Báo trùng, Đổi ca',
    emptyMessage: 'Chưa có ca nào. Chọn ảnh bảng ca để MyFlow xếp lịch cho bạn.',
    emptyAction: 'Chọn ảnh bảng ca',
    usesShifts: true,
    usesPhoneCalendar: false,
  );

  static const office = Profile(
    id: 'office',
    label: 'Giờ hành chính',
    icon: LucideIcons.briefcase,
    blurb: 'Google Calendar, Outlook trên điện thoại',
    defaultSource: 'Lịch điện thoại',
    unit: 'giờ',
    session: 'cuộc hẹn',
    place: 'địa điểm',
    pillars: 'Hẹn nhóm, Hỏi nhanh',
    emptyMessage: 'Chưa có lịch. Bật đọc lịch điện thoại để MyFlow biết khi nào bạn bận.',
    emptyAction: 'Bật đọc lịch điện thoại',
    usesShifts: false,
    usesPhoneCalendar: true,
  );

  static const all = [student, learnerWorker, shiftWorker, office];

  static Profile of(String? id) => all.firstWhere((p) => p.id == id, orElse: () => student);
}
