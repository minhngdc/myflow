import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/models.dart';

/// Nội dung widget màn hình chính Android: lớp hoặc ca kế tiếp và phòng.
class WidgetContent {
  const WidgetContent(this.label, this.title, this.time, this.place);
  final String label;
  final String title;
  final String time;
  final String place;
}

WidgetContent widgetContent(AppData data, DateTime now) {
  Occurrence? next;
  for (final o in data.occurrences(now, addDays(dateOnly(now), 14))) {
    final k = o.event.kind;
    if ((k == EventKind.klass || k == EventKind.shift) && o.end.isAfter(now)) {
      next = o;
      break;
    }
  }
  if (next == null) {
    return const WidgetContent('MyFlow', 'Không có lớp hoặc ca sắp tới', '', '');
  }
  final label = next.event.kind == EventKind.shift ? 'Ca kế tiếp' : 'Lớp kế tiếp';
  final today = sameDay(next.start, now);
  final day = today ? 'Hôm nay' : '${weekdayName(next.start)} ${dm(next.start)}';
  final loc = next.location;
  return WidgetContent(label, next.event.title,
      '$day · ${hm(next.start)}–${hm(next.end)}',
      loc == null || loc.isEmpty ? '' : 'Phòng / địa điểm: $loc');
}

abstract class HomeWidgetService {
  Future<void> update(AppData data);
}

class NoopHomeWidgetService implements HomeWidgetService {
  @override
  Future<void> update(AppData data) async {}
}

class AndroidHomeWidgetService implements HomeWidgetService {
  static const _provider = 'vn.myflow.myflow.NextClassWidgetProvider';

  @override
  Future<void> update(AppData data) async {
    final c = widgetContent(data, DateTime.now());
    await HomeWidget.saveWidgetData<String>('w_label', c.label);
    await HomeWidget.saveWidgetData<String>('w_title', c.title);
    await HomeWidget.saveWidgetData<String>('w_time', c.time);
    await HomeWidget.saveWidgetData<String>('w_place', c.place);
    await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
  }
}

final homeWidgetServiceProvider = Provider<HomeWidgetService>(
    (ref) => defaultTargetPlatform == TargetPlatform.android
        ? AndroidHomeWidgetService()
        : NoopHomeWidgetService());
