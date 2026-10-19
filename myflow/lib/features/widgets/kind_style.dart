import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';

/// Sắc thái theo loại: xanh dương buổi học, xanh ngọc ca làm, cam thi, xanh lá nhóm, tím sự kiện.
Tone kindTone(EventKind k) {
  switch (k) {
    case EventKind.klass:
      return Tone.klass;
    case EventKind.shift:
      return Tone.shift;
    case EventKind.exam:
      return Tone.deadline;
    case EventKind.meeting:
      return Tone.group;
    case EventKind.event:
      return Tone.suggest;
  }
}

Color kindColor(EventKind k) {
  switch (k) {
    case EventKind.klass:
      return FlowColors.klass;
    case EventKind.shift:
      return FlowColors.shift;
    case EventKind.exam:
      return FlowColors.deadline;
    case EventKind.meeting:
      return FlowColors.group;
    case EventKind.event:
      return FlowColors.suggest;
  }
}

IconData kindIcon(EventKind k) {
  switch (k) {
    case EventKind.klass:
      return LucideIcons.graduationCap;
    case EventKind.shift:
      return LucideIcons.coffee;
    case EventKind.exam:
      return LucideIcons.squarePen;
    case EventKind.meeting:
      return LucideIcons.users;
    case EventKind.event:
      return LucideIcons.calendarClock;
  }
}
