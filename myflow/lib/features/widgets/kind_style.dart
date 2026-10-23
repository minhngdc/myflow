import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';

/// Sắc thái theo loại: xanh dương buổi học, xanh ngọc ca làm, xanh chàm sự kiện đời sống,
/// cam thi và hạn nộp, xanh lá buổi hẹn nhóm.
Tone kindTone(EventKind k) => switch (k) {
      EventKind.klass => Tone.klass,
      EventKind.shift => Tone.shift,
      EventKind.event || EventKind.trip => Tone.event,
      EventKind.exam || EventKind.deadline => Tone.deadline,
      EventKind.meeting => Tone.group,
    };

Color kindColor(EventKind k) => switch (k) {
      EventKind.klass => FlowColors.klass,
      EventKind.shift => FlowColors.shift,
      EventKind.event || EventKind.trip => FlowColors.event,
      EventKind.exam || EventKind.deadline => FlowColors.deadline,
      EventKind.meeting => FlowColors.group,
    };

IconData kindIcon(EventKind k) => switch (k) {
      EventKind.klass => LucideIcons.graduationCap,
      EventKind.shift => LucideIcons.coffee,
      EventKind.exam => LucideIcons.squarePen,
      EventKind.meeting => LucideIcons.usersRound,
      EventKind.event => LucideIcons.calendarHeart,
      EventKind.deadline => LucideIcons.hourglass,
      EventKind.trip => LucideIcons.luggage,
    };
