import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';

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
      return Icons.school_outlined;
    case EventKind.shift:
      return Icons.work_outline;
    case EventKind.exam:
      return Icons.edit_note;
    case EventKind.meeting:
      return Icons.groups_outlined;
    case EventKind.event:
      return Icons.event_outlined;
  }
}
