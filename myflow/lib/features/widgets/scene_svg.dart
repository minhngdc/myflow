// Khung cảnh tuần (N8) và ngọn lửa streak (N2) vẽ bằng SVG dựng trong code, hiển thị bằng flutter_svg.
// Cùng bản vẽ với prototype HTML (docs/prototype): nhân vật tự chọn đứng trong nền "nhà", Ghim là tờ note trên tường.
// Bản app dùng ảnh tạo theo phụ lục 20 có thể thay từng lớp mà không đổi luật trạng thái.
import '../../domain/scene_state.dart';

const _k = '#3B2A20';
const _o = 'stroke="$_k" stroke-width="2" stroke-linejoin="round"';

/// Màu áo (4 lựa chọn) và tên.
const hoodColors = ['#8FD3B6', '#F28B7A', '#8CC4F0', '#F6CF5B'];
const hoodNames = ['Bạc hà', 'San hô', 'Trời', 'Hoa cúc'];
const speciesNames = {'cat': 'Mèo mướp', 'dog': 'Cún vàng', 'person': 'Người'};
const homeNames = {'ban_hoc': 'Góc bàn học', 'van_phong': 'Văn phòng', 'phong_tro': 'Phòng trọ'};

/// Tư thế nhân vật (ứng với trạng thái khung cảnh, thêm "đứng" cho cảnh hội và "ngủ" cho đêm).
enum Pose { normal, busy, chill, trip, cheers, celebrate, read, sleep, torch, stand }

Pose poseOf(SceneMood m) => switch (m) {
      SceneMood.reading => Pose.read,
      SceneMood.night => Pose.sleep,
      SceneMood.trip => Pose.trip,
      SceneMood.busy => Pose.busy,
      SceneMood.meetup => Pose.cheers,
      SceneMood.chill => Pose.chill,
      SceneMood.normal => Pose.normal,
      SceneMood.celebrate => Pose.celebrate,
      SceneMood.milestone => Pose.torch,
    };

String _n(num v) {
  if (v is int) return '$v';
  final d = v.toDouble();
  if (d == d.roundToDouble()) return d.round().toString();
  return d.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// Một nhân vật ở toạ độ ([x], [y]) chân, tỉ lệ [s].
String avatarSvg(String sp, int ci, Pose st, num x, num y, num s) {
  final hood = hoodColors[ci % hoodColors.length];
  final fur = sp == 'cat' ? '#F2A65A' : (sp == 'dog' ? '#EBCB95' : '#F6D3B8');
  final dark = sp == 'cat' ? '#D9822B' : (sp == 'dog' ? '#C99A5B' : '#2A2420');
  String arm(num x1, num y1, num x2, num y2, [num? cx, num? cy]) {
    final d = cx == null ? 'M$x1 ${y1}L$x2 $y2' : 'M$x1 ${y1}Q$cx $cy $x2 $y2';
    return '<path d="$d" fill="none" stroke="$_k" stroke-width="10" stroke-linecap="round"/>'
        '<path d="$d" fill="none" stroke="$hood" stroke-width="6.4" stroke-linecap="round"/>'
        '<circle cx="$x2" cy="$y2" r="4.3" fill="$fur" $_o/>';
  }

  const hy = -58;
  final back = StringBuffer();
  final body = StringBuffer();
  final held = StringBuffer();
  final arms = StringBuffer();
  final head = StringBuffer();
  final top = StringBuffer();
  final front = StringBuffer();
  if (st == Pose.torch) back.write('<path d="M-15 -36Q-30 -12 -22 -2H22Q30 -12 15 -36Z" fill="#F2A04A" $_o/>');
  if (sp == 'cat') {
    back.write('<path d="M14 -9C30 -10 33 -28 24 -37" fill="none" stroke="$_k" stroke-width="8.5" stroke-linecap="round"/>'
        '<path d="M14 -9C30 -10 33 -28 24 -37" fill="none" stroke="$fur" stroke-width="5" stroke-linecap="round"/>');
  }
  if (sp == 'dog') {
    back.write('<path d="M15 -12Q27 -14 27 -26" fill="none" stroke="$_k" stroke-width="8.5" stroke-linecap="round"/>'
        '<path d="M15 -12Q27 -14 27 -26" fill="none" stroke="$fur" stroke-width="5" stroke-linecap="round"/>');
  }
  final feet = sp == 'person' ? '#3A3A3A' : fur;
  body.write('<ellipse cx="-8" cy="-3" rx="7" ry="4.5" fill="$feet" $_o/><ellipse cx="8" cy="-3" rx="7" ry="4.5" fill="$feet" $_o/>');
  body.write('<rect x="-18" y="-39" width="36" height="35" rx="13" fill="$hood" $_o/>'
      '<path d="M-9 -15H9" stroke="$_k" stroke-width="1.6" opacity=".45" stroke-linecap="round"/>');
  switch (st) {
    case Pose.normal:
      held.write('<rect x="-15" y="-27" width="30" height="15" rx="2" fill="#D5DCE6" $_o/>'
          '<circle cx="0" cy="-20" r="2" fill="#9AA6B8"/>'
          '<rect x="-19" y="-12" width="38" height="4.5" rx="2" fill="#B9C2CF" $_o/>');
      arms.write(arm(-15, -30, -9, -14) + arm(15, -30, 9, -14));
    case Pose.busy:
      arms.write(arm(-15, -30, -24, -15) + arm(15, -30, 26, -55, 26, -38));
      front.write('<path d="M26 -57L32 -72" stroke="#2F6FEB" stroke-width="4" stroke-linecap="round"/>'
          '<path d="M32 -72l1.4 -3.4" stroke="$_k" stroke-width="2" stroke-linecap="round"/>'
          '<path d="M-34 -64h-9M-36 -54h-11M-34 -44h-8" stroke="$_k" stroke-width="2" stroke-linecap="round" opacity=".45"/>');
    case Pose.chill:
      held.write('<path d="M-7 -37H8L6 -18H-5Z" fill="#EBD5B3" $_o/><circle cx="-1" cy="-22" r="1.6" fill="#5A3A28"/>'
          '<circle cx="3" cy="-23" r="1.6" fill="#5A3A28"/><circle cx="1" cy="-20" r="1.6" fill="#5A3A28"/>'
          '<path d="M3 -37L7 -48" stroke="#D9462F" stroke-width="2.4" stroke-linecap="round"/>');
      arms.write(arm(-15, -30, -6, -25) + arm(15, -30, 7, -25));
    case Pose.trip:
      back.write('<rect x="20" y="-25" width="19" height="25" rx="3" fill="#F6CF5B" $_o/>'
          '<path d="M25 -25v-7h9v7" fill="none" stroke="$_k" stroke-width="2"/>'
          '<path d="M24 -14h11" stroke="$_k" stroke-width="1.5" opacity=".5"/>');
      arms.write(arm(15, -30, 29, -32) + arm(-15, -30, -27, -54, -32, -38));
    case Pose.cheers:
      arms.write(arm(-15, -30, -24, -15) + arm(15, -30, 25, -52, 27, -36));
      front.write('<path d="M19 -66H32L30.5 -53H20.5Z" fill="#F2B33D" $_o/><path d="M19 -66q6.5 -5 13 0" fill="#FFF6E0" $_o/>');
    case Pose.celebrate:
      arms.write(arm(-15, -30, -27, -56, -27, -40) + arm(15, -30, 27, -56, 27, -40));
      const cf = [
        ['#F28B7A', -38, -88, 20],
        ['#8CC4F0', 36, -92, -15],
        ['#F6CF5B', -44, -62, 40],
        ['#8FD3B6', 44, -70, 10],
        ['#7B5CD6', -20, -100, -30],
        ['#F2A04A', 22, -104, 25],
      ];
      for (final c in cf) {
        front.write('<rect x="${c[1]}" y="${c[2]}" width="6" height="3.5" rx="1" fill="${c[0]}" '
            'transform="rotate(${c[3]} ${c[1]} ${c[2]})"/>');
      }
    case Pose.read:
      arms.write(arm(-15, -30, -24, -15) + arm(15, -30, 21, -42, 26, -32));
    case Pose.sleep:
      held.write('<ellipse cx="0" cy="-22" rx="17" ry="9.5" fill="#FFFFFF" $_o/>');
      arms.write(arm(-15, -30, -7, -24) + arm(15, -30, 7, -24));
    case Pose.torch:
      arms.write(arm(-15, -30, -24, -15) + arm(15, -30, 25, -54, 27, -38));
      front.write('<path d="M25 -54L27 -74" stroke="#8A5A44" stroke-width="4" stroke-linecap="round"/>'
          '<path d="M27 -96c4 6 9 9 9 16a9 9 0 0 1 -18 0c0 -5 3 -7 5 -10c0 3 2 4 3 4c-1 -4 0 -7 1 -10z" fill="#F2711C" $_o/>'
          '<path d="M27 -84c2 3 4 4 4 7a4 4 0 0 1 -8 0c0 -2 2 -3 2 -4c1 1 2 0 2 -3z" fill="#FFC94A"/>');
    case Pose.stand:
      arms.write(arm(-15, -30, -22, -14) + arm(15, -30, 22, -14));
  }
  // Đầu
  if (sp == 'cat') {
    head.write('<path d="M-20 ${hy - 7}L-15 ${hy - 29}L-2 ${hy - 19}Z" fill="$fur" $_o/>'
        '<path d="M20 ${hy - 7}L15 ${hy - 29}L2 ${hy - 19}Z" fill="$fur" $_o/>'
        '<path d="M-15 ${hy - 12}L-13.5 ${hy - 23}L-7 ${hy - 18}Z M15 ${hy - 12}L13.5 ${hy - 23}L7 ${hy - 18}Z" fill="#F4A3A8"/>');
  }
  head.write('<circle cx="0" cy="$hy" r="22" fill="$fur" $_o/>');
  if (sp == 'dog') {
    head.write('<ellipse cx="-20" cy="${hy - 1}" rx="7" ry="13" transform="rotate(16 -20 ${hy - 1})" fill="$dark" $_o/>'
        '<ellipse cx="20" cy="${hy - 1}" rx="7" ry="13" transform="rotate(-16 20 ${hy - 1})" fill="$dark" $_o/>'
        '<ellipse cx="0" cy="${hy + 8}" rx="9" ry="6.5" fill="#F7E4C2"/>');
  }
  if (sp == 'person') {
    head.write('<path d="M-23 ${hy + 3}C-26 ${hy - 31} 26 ${hy - 31} 23 ${hy + 3}C19 ${hy - 9} 6 ${hy - 14} -5 ${hy - 12}'
        'C-13 ${hy - 10} -19 ${hy - 4} -23 ${hy + 3}Z" fill="$dark" $_o/>');
  }
  if (sp == 'cat') {
    head.write('<path d="M0 ${hy - 21}v6M-6 ${hy - 20}v5M6 ${hy - 20}v5" stroke="$dark" stroke-width="2.6" stroke-linecap="round"/>');
  }
  head.write('<circle cx="-13" cy="${hy + 7}" r="3.6" fill="#F28B7A" opacity=".45"/>'
      '<circle cx="13" cy="${hy + 7}" r="3.6" fill="#F28B7A" opacity=".45"/>');
  const ln = 'fill="none" stroke="$_k" stroke-width="2.2" stroke-linecap="round"';
  String eye(num ex, num ey) => '<circle cx="$ex" cy="$ey" r="2.9" fill="$_k"/>';
  String fEye(num ex, num ey) =>
      '<path d="M$ex ${ey - 6.5}C${ex + 4.5} ${ey - 2} ${ex + 4.5} ${ey + 3.5} $ex ${ey + 4}C${ex - 4.5} ${ey + 3.5} '
      '${ex - 4.5} ${ey - 2} $ex ${ey - 6.5}Z" fill="#FF7A1A" stroke="$_k" stroke-width="1.2"/>'
      '<ellipse cx="$ex" cy="${ey + 1}" rx="1.6" ry="2.2" fill="#FFE08A"/>';
  const ey = hy + 1;
  final happy = st == Pose.celebrate || st == Pose.cheers || st == Pose.torch;
  if (st == Pose.busy) {
    head.write(fEye(-8, ey) + fEye(8, ey));
  } else if (st == Pose.chill) {
    head.write('<path d="M-11 ${ey}q3 3 6 0M5 ${ey}q3 3 6 0" $ln/>');
  } else if (happy) {
    head.write('<path d="M-11 ${ey + 1}q3 -4 6 0M5 ${ey + 1}q3 -4 6 0" $ln/>');
  } else if (st == Pose.sleep) {
    head.write('<path d="M-11 ${ey}h6M5 ${ey}h6" $ln/>');
  } else if (st == Pose.read) {
    head.write('<path d="M-11 ${ey}h6" $ln/>${eye(8, ey)}');
  } else {
    head.write(eye(-8, ey) + eye(8, ey));
  }
  if (sp == 'person' && st != Pose.sleep) {
    head.write('<circle cx="-8" cy="$ey" r="6" fill="none" stroke="$_k" stroke-width="1.6"/>'
        '<circle cx="8" cy="$ey" r="6" fill="none" stroke="$_k" stroke-width="1.6"/>'
        '<path d="M-2 ${ey}h4" stroke="$_k" stroke-width="1.6"/>');
  }
  if (sp == 'cat') head.write('<path d="M-2.6 ${hy + 5}h5.2l-2.6 3z" fill="#E07A83"/>');
  if (sp == 'dog') head.write('<ellipse cx="0" cy="${hy + 5.5}" rx="3.6" ry="2.6" fill="$_k"/>');
  const my = hy + 11;
  if (st == Pose.busy) {
    head.write('<path d="M-6 ${my - 1}q6 8 12 0z" fill="$_k"/>');
  } else if (happy) {
    head.write('<path d="M-6 ${my - 1}q6 8 12 0z" fill="#B2453A" stroke="$_k" stroke-width="1.6" stroke-linejoin="round"/>');
  } else if (st == Pose.sleep) {
    head.write('<ellipse cx="0" cy="${my + 1}" rx="3" ry="3.6" fill="$_k"/>');
  } else if (sp == 'cat') {
    head.write('<path d="M-4.5 ${my - 1}q2.25 3 4.5 0q2.25 3 4.5 0" $ln/>');
  } else {
    head.write('<path d="M-5 ${my - 1}q5 5 10 0" $ln/>');
  }
  if (st == Pose.busy) {
    top.write('<path d="M-22 ${hy - 9}Q0 ${hy - 17} 22 ${hy - 9}L22 ${hy - 3.5}Q0 ${hy - 11.5} -22 ${hy - 3.5}Z" fill="#D9462F" $_o/>'
        '<path d="M-21 ${hy - 6}l-11 4M-21 ${hy - 6}l-10 -5" stroke="#D9462F" stroke-width="3.6" stroke-linecap="round"/>');
  }
  if (st == Pose.trip) {
    top.write('<rect x="-15" y="${hy - 19}" width="12" height="7" rx="3.5" fill="#2A2A33" $_o/>'
        '<rect x="3" y="${hy - 19}" width="12" height="7" rx="3.5" fill="#2A2A33" $_o/>'
        '<path d="M-3 ${hy - 16}h6" stroke="$_k" stroke-width="2"/>');
  }
  if (st == Pose.sleep) {
    top.write('<path d="M-21 ${hy - 6}Q-6 ${hy - 42} 31 ${hy - 31}Q13 ${hy - 24} 21 ${hy - 6}Q0 ${hy - 14} -21 ${hy - 6}Z" fill="#7B5CD6" $_o/>'
        '<circle cx="31" cy="${hy - 31}" r="4.5" fill="#FFFFFF" $_o/>'
        '<path d="M28 ${hy - 50}h7l-7 8h7M39 ${hy - 60}h5l-5 6h5" fill="none" stroke="$_k" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>');
  }
  if (st == Pose.read) {
    front.write('<path d="M14 -48L21 -37" stroke="#8A5A44" stroke-width="4.5" stroke-linecap="round"/>'
        '<circle cx="8" cy="$ey" r="9.5" fill="#BEE1FF" fill-opacity=".45" stroke="$_k" stroke-width="3"/>');
  }
  return '<g transform="translate(${_n(x)} ${_n(y)}) scale(${_n(s)})">$back$body$held$arms$head$top$front</g>';
}

/// Ghim: tờ note vàng, góc gập, ghim đỏ; biểu cảm vẽ trên mặt giấy.
String ghimSvg(String face, num x, num y, num size) {
  const dots = '<circle cx="49" cy="60" r="4" fill="#3A2E0B" stroke="none"/><circle cx="71" cy="60" r="4" fill="#3A2E0B" stroke="none"/>';
  final f = switch (face) {
    'read' => '<path d="M42 60h14M64 60h14M54 74h12"/><path d="M26 46h68" stroke="#2F5FD0" stroke-width="3" stroke-dasharray="3 5"/>',
    'worry' => '<path d="M41 47l13-4M79 47l-13-4M50 76q5-5 10 0t10 0"/>$dots',
    'cheer' => '<path d="M43 49q6-4 12 0M52 72q8 6 16 0"/>$dots',
    'wink' => '<circle cx="49" cy="60" r="4" fill="#3A2E0B" stroke="none"/><path d="M65 60q6-7 12 0"/><path d="M50 68q10 14 20 0z" fill="#3A2E0B"/>',
    _ => '<path d="M44 58q6-8 12 0M64 58q6-8 12 0M48 70q12 12 24 0"/>',
  };
  return '<g transform="translate(${_n(x)} ${_n(y)}) scale(${_n(size / 120)})">'
      '<path d="M16 22h88v64l-24 24H16z" fill="#FFD966"/><path d="M80 110V86h24z" fill="#E0B020"/>'
      '<circle cx="60" cy="20" r="8" fill="#D9462F"/>'
      '<g fill="none" stroke="#3A2E0B" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">$f</g></g>';
}

String _bg(SceneBg bg, {bool busy = false}) {
  switch (bg) {
    case SceneBg.desk:
      final papers = busy
          ? [for (var i = 0; i < 5; i++) '<rect x="${246 + (i % 2) * 2}" y="${82 - i * 6}" width="24" height="6" fill="#FFFFFF" stroke="$_k" stroke-width="1.4"/>'].join()
          : '';
      return '<rect width="320" height="150" fill="#F6EBD9"/><rect y="118" width="320" height="32" fill="#E3CDAE"/>'
          '<path d="M0 118H320" stroke="#C9AE88" stroke-width="2"/>'
          '<rect x="20" y="16" width="74" height="50" rx="4" fill="#D9A86C" stroke="$_k" stroke-width="2"/>'
          '<rect x="62" y="24" width="22" height="16" fill="#FFFFFF" transform="rotate(4 73 32)"/>'
          '<rect x="66" y="44" width="18" height="14" fill="#DCEBFA" transform="rotate(-5 75 51)"/>'
          '<rect x="204" y="14" width="64" height="54" rx="4" fill="#CFE6F5" stroke="$_k" stroke-width="2"/>'
          '<path d="M236 14V68M204 41H268" stroke="$_k" stroke-width="2"/><circle cx="254" cy="28" r="6" fill="#FFF3C4"/>'
          '<path d="M280 62q-6 -14 4 -22q2 10 -2 22M284 62q6 -12 14 -12q-4 8 -12 12" fill="#7FB77E" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="276" y="62" width="16" height="12" rx="2" fill="#E2725B" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="190" y="88" width="122" height="7" rx="2" fill="#B98455" stroke="$_k" stroke-width="2"/>'
          '<rect x="196" y="95" width="6" height="23" fill="#9C6B42" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="298" y="95" width="6" height="23" fill="#9C6B42" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="276" y="72" width="26" height="6" rx="1" fill="#8CC4F0" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="278" y="78" width="24" height="10" rx="1" fill="#F28B7A" stroke="$_k" stroke-width="1.5"/>'
          '<path d="M212 88V77l8 -3" fill="none" stroke="$_k" stroke-width="2.2"/>'
          '<path d="M216 71l11 -1 1 8z" fill="#F6CF5B" stroke="$_k" stroke-width="1.8"/>$papers';
    case SceneBg.office:
      final papers = busy
          ? [for (var i = 0; i < 4; i++) '<rect x="${204 + (i % 2) * 2}" y="${82 - i * 6}" width="18" height="6" fill="#FFFFFF" stroke="$_k" stroke-width="1.4"/>'].join()
          : '';
      return '<rect width="320" height="150" fill="#E9EEF3"/><rect y="118" width="320" height="32" fill="#C9D2DC"/>'
          '<path d="M0 118H320" stroke="#AEB9C6" stroke-width="2"/>'
          '<circle cx="132" cy="30" r="13" fill="#FFFFFF" stroke="$_k" stroke-width="2"/>'
          '<path d="M132 30V22M132 30l6 3" stroke="$_k" stroke-width="2" stroke-linecap="round"/>'
          '<rect x="22" y="18" width="60" height="40" rx="3" fill="#FFFFFF" stroke="$_k" stroke-width="2"/>'
          '<path d="M30 30h44M30 38h30M30 46h38" stroke="#8CC4F0" stroke-width="3" stroke-linecap="round"/>'
          '<rect x="196" y="88" width="116" height="7" rx="2" fill="#D9DEE5" stroke="$_k" stroke-width="2"/>'
          '<rect x="202" y="95" width="6" height="23" fill="#AEB9C6"/><rect x="298" y="95" width="6" height="23" fill="#AEB9C6"/>'
          '<rect x="226" y="52" width="48" height="30" rx="3" fill="#2A3240" stroke="$_k" stroke-width="2"/>'
          '<rect x="230" y="56" width="40" height="22" fill="#8CC4F0"/><path d="M250 82v6M240 88h20" stroke="$_k" stroke-width="2.4"/>'
          '<rect x="284" y="72" width="14" height="16" rx="2" fill="#E2725B" stroke="$_k" stroke-width="1.5"/>'
          '<path d="M291 72q-8 -14 0 -22q8 8 0 22" fill="#7FB77E" stroke="$_k" stroke-width="1.5"/>$papers';
    case SceneBg.room:
      const lights = ['#F6CF5B', '#F28B7A', '#8FD3B6', '#8CC4F0'];
      final bulbs = [
        for (var i = 0; i < 11; i++) '<circle cx="${20 + i * 28}" cy="${24 + (i % 3) * 3}" r="3.4" fill="${lights[i % 4]}"/>'
      ].join();
      final papers = busy
          ? [for (var i = 0; i < 3; i++) '<rect x="${258 + i}" y="${90 - i * 6}" width="22" height="6" fill="#FFFFFF" stroke="$_k" stroke-width="1.4"/>'].join()
          : '';
      return '<rect width="320" height="150" fill="#F3E3E8"/><rect y="118" width="320" height="32" fill="#D9C2B0"/>'
          '<path d="M0 118H320" stroke="#BFA48F" stroke-width="2"/>'
          '<path d="M8 20Q60 34 110 22T210 24T318 18" fill="none" stroke="$_k" stroke-width="1.3"/>$bulbs'
          '<rect x="20" y="40" width="50" height="78" rx="3" fill="#CFE6F5" stroke="$_k" stroke-width="2"/>'
          '<path d="M45 40v78" stroke="$_k" stroke-width="2"/>'
          '<rect x="212" y="50" width="100" height="10" rx="3" fill="#B98455" stroke="$_k" stroke-width="2"/>'
          '<rect x="216" y="40" width="92" height="11" rx="5" fill="#FFFFFF" stroke="$_k" stroke-width="2"/>'
          '<rect x="214" y="60" width="6" height="58" fill="#9C6B42"/><rect x="304" y="60" width="6" height="58" fill="#9C6B42"/>'
          '<path d="M226 60v58M226 74h-8M226 90h-8M226 106h-8" stroke="#9C6B42" stroke-width="3"/>'
          '<rect x="250" y="96" width="44" height="22" rx="3" fill="#F6CF5B" stroke="$_k" stroke-width="2"/>$papers';
    case SceneBg.cafe:
      final awning = [
        for (var i = 0; i < 8; i++)
          '<path d="M${_n(150 + i * 21.25)} 34h21.25l-2 12h-17.25z" fill="${i.isOdd ? '#FFFFFF' : '#D9462F'}" stroke="$_k" stroke-width="1.4"/>'
      ].join();
      return '<rect width="320" height="150" fill="#FCE9C8"/><rect x="150" y="34" width="170" height="84" fill="#F2D2A8" stroke="$_k" stroke-width="2"/>$awning'
          '<rect x="170" y="58" width="44" height="40" fill="#8A5A44" stroke="$_k" stroke-width="2"/>'
          '<rect x="236" y="58" width="60" height="30" fill="#CFE6F5" stroke="$_k" stroke-width="2"/>'
          '<path d="M44 118V64" stroke="#8A5A44" stroke-width="9"/>'
          '<circle cx="44" cy="40" r="36" fill="#7FB77E" stroke="$_k" stroke-width="2"/><circle cx="20" cy="50" r="16" fill="#8FC58C"/>'
          '<rect y="118" width="320" height="32" fill="#CFC7BC"/><path d="M0 118H320" stroke="#A9A096" stroke-width="2"/>'
          '<rect x="196" y="100" width="34" height="5" rx="2" fill="#9C6B42" stroke="$_k" stroke-width="1.5"/>'
          '<path d="M200 105v13M226 105v13" stroke="#9C6B42" stroke-width="3"/>'
          '<rect x="176" y="106" width="16" height="12" rx="2" fill="#D9462F" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="236" y="106" width="16" height="12" rx="2" fill="#2F6FEB" stroke="$_k" stroke-width="1.5"/>'
          '<rect x="268" y="106" width="16" height="12" rx="2" fill="#D9462F" stroke="$_k" stroke-width="1.5"/>';
    case SceneBg.beach:
      return '<rect width="320" height="150" fill="#CDEBFA"/><circle cx="272" cy="30" r="15" fill="#FFD45E"/>'
          '<path d="M220 26q12 -8 24 0q10 -6 20 2z" fill="#FFFFFF"/>'
          '<rect y="78" width="320" height="28" fill="#5FB3D9"/>'
          '<path d="M10 88q10 -4 20 0t20 0M120 96q10 -4 20 0t20 0M230 86q10 -4 20 0t20 0" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round"/>'
          '<rect y="104" width="320" height="46" fill="#F3DDA6"/><path d="M0 104H320" stroke="#E2C887" stroke-width="2"/>'
          '<path d="M44 118C40 96 44 74 54 56" fill="none" stroke="#8A5A44" stroke-width="6" stroke-linecap="round"/>'
          '<path d="M54 56q-24 -6 -34 6q16 -4 34 -6zM54 56q-8 -20 -26 -22q12 8 26 22zM54 56q16 -18 34 -12q-18 0 -34 12zM54 56q22 0 30 14q-14 -10 -30 -14z" fill="#5FA35C" stroke="$_k" stroke-width="1.5"/>'
          '<path d="M270 118l-2 -26M262 92q8 -10 16 0" fill="none" stroke="$_k" stroke-width="2"/>'
          '<path d="M254 92q14 -16 28 0z" fill="#F28B7A" stroke="$_k" stroke-width="1.6"/>';
    case SceneBg.mountain:
      String pine(num x, num b, num h, String c) =>
          '<path d="M$x ${b - h}L${_n(x + h * .34)} ${b}H${_n(x - h * .34)}Z" fill="$c" stroke="$_k" stroke-width="1.4"/>'
          '<path d="M$x ${b}v6" stroke="#6B4A36" stroke-width="2.4"/>';
      return '<rect width="320" height="150" fill="#DDE8E4"/><circle cx="250" cy="30" r="12" fill="#FFF3C4"/>'
          '<ellipse cx="90" cy="104" rx="140" ry="44" fill="#B7CFC4"/><ellipse cx="270" cy="108" rx="120" ry="40" fill="#A8C4B6"/>'
          '${pine(20, 104, 40, '#4E8B6B')}${pine(62, 100, 30, '#5E9B7A')}${pine(220, 104, 44, '#4E8B6B')}'
          '${pine(262, 100, 34, '#5E9B7A')}${pine(300, 106, 46, '#4E8B6B')}'
          '<rect y="78" width="320" height="16" fill="#FFFFFF" opacity=".35"/>'
          '<rect y="112" width="320" height="38" fill="#A8C49A"/><path d="M0 112H320" stroke="#8DAE80" stroke-width="2"/>'
          '<path d="M150 104v14M180 104v14M210 104v14M140 108H220M140 114H220" stroke="#8A5A44" stroke-width="3"/>';
    case SceneBg.city:
      return '<rect width="320" height="150" fill="#EAF1F7"/>'
          '<path d="M0 118V70h30V50h26v30h24V40h34v40h20V60h30v58zM170 118V56h40v24h26V44h30v38h20V64h34v54z" fill="#D7E0EA"/>'
          '<path d="M44 62h6M44 70h6M96 52h8M96 62h8M188 66h8M188 76h8M252 56h8M252 66h8" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round"/>'
          '<rect y="118" width="320" height="32" fill="#CFD6DD"/><path d="M0 118H320" stroke="#AEB9C6" stroke-width="2"/>';
  }
}

String _dream(SceneBg bg, String id) =>
    '<defs><clipPath id="${id}d"><ellipse cx="238" cy="32" rx="42" ry="24"/></clipPath></defs>'
    '<circle cx="150" cy="50" r="3" fill="#FFFFFF" stroke="$_k" stroke-width="1.5"/>'
    '<circle cx="166" cy="44" r="4.5" fill="#FFFFFF" stroke="$_k" stroke-width="1.5"/>'
    '<circle cx="184" cy="38" r="6" fill="#FFFFFF" stroke="$_k" stroke-width="1.5"/>'
    '<g clip-path="url(#${id}d)"><g transform="translate(196 8) scale(.27)">${_bg(bg)}</g></g>'
    '<ellipse cx="238" cy="32" rx="42" ry="24" fill="none" stroke="$_k" stroke-width="2"/>';

int _ids = 0;

/// Khung cảnh tuần 320×150: nền, nhân vật, Ghim trên tường; [dream] vẽ bong bóng mơ chuyến đi.
String sceneSvg({
  required SceneMood mood,
  required SceneBg bg,
  required String species,
  required int color,
  SceneBg? dream,
  bool ghim = true,
  List<(String, int, Pose)>? members,
  double gap = 50,
  double memberScale = .68,
  double cx = 160,
}) {
  final id = 'sc${++_ids}';
  final g = StringBuffer(_bg(bg, busy: mood == SceneMood.busy));
  if (members != null) {
    final n = members.length;
    for (var i = 0; i < n; i++) {
      final (sp, ci, pose) = members[i];
      g.write(avatarSvg(sp, ci, pose, cx + (i - (n - 1) / 2) * gap, 134, memberScale));
    }
  } else {
    if (mood == SceneMood.night) {
      g.write('<rect width="320" height="150" fill="#1B2340" opacity=".55"/><circle cx="250" cy="28" r="9" fill="#FFF3C4"/>');
    }
    g.write(avatarSvg(species, color, poseOf(mood), 118, 130, 1.02));
    if (dream != null) g.write(_dream(dream, id));
  }
  if (ghim) {
    final face = switch (mood) {
      SceneMood.reading => 'read',
      SceneMood.busy => 'cheer',
      _ => 'happy',
    };
    g.write(ghimSvg(face, 8, 6, 30));
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 150">$g</svg>';
}

/// Đầu và thân nhân vật trong ô vuông (avatar ở chọn nhân vật, bản đồ giờ rảnh, tường ảnh).
String avatarHeadSvg(String species, int color, {Pose pose = Pose.normal}) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-29 -94 58 58">${avatarSvg(species, color, pose, 0, 0, 1)}</svg>';

/// Nhân vật toàn thân (thẻ mốc, empty state).
String avatarFullSvg(String species, int color, {Pose pose = Pose.normal}) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-48 -108 96 112">${avatarSvg(species, color, pose, 0, 0, 1)}</svg>';

/// Ngọn lửa 24×24 theo hình thái streak.
String flameSvg(FlameStage stage) {
  final p = switch (stage) {
    FlameStage.spark => ('#F6B26B', '#FFE08A', .72),
    FlameStage.orange => ('#F2711C', '#FFC94A', 1.0),
    FlameStage.big => ('#E2461A', '#FFB627', 1.0),
    FlameStage.blue => ('#2F6FEB', '#A9DAFF', 1.0),
    FlameStage.faint => ('#F2C4A0', '#FCE7D2', .9),
    FlameStage.logs => ('#F2711C', '#FFC94A', .85),
    FlameStage.ember => ('#9B5B3A', '#F2A04A', .5),
    FlameStage.none => ('#D5DCE6', '#EEF2F8', .7),
  };
  final k = p.$3;
  final tr = 'translate(${_n(12 - 12 * k)} ${_n((1 - k) * 18)}) scale(${_n(k)})';
  final g = StringBuffer();
  if (stage != FlameStage.ember) {
    g.write('<g transform="$tr"><path d="M12 1.5c1.2 4 6.5 6.3 6.5 12.4a6.5 6.5 0 0 1 -13 0c0 -3.2 2 -5.2 3.2 -6.4'
        'c0 2.2 1 3.2 2.1 3.2c-1 -3.3 0 -6.4 1.2 -9.2z" fill="${p.$1}"${stage == FlameStage.faint ? ' opacity=".8"' : ''}/>'
        '<path d="M12 11.5c1 2 3.1 3.1 3.1 5.3a3.1 3.1 0 0 1 -6.2 0c0 -1.2 1 -2.1 1.1 -3.1c1 1 2 0 2 -2.2z" fill="${p.$2}"/></g>');
  }
  if (stage == FlameStage.logs || stage == FlameStage.ember) {
    g.write('<path d="M4 21.5l16 -3M4 18.5l16 3" stroke="#8A5A44" stroke-width="2.6" stroke-linecap="round"/>');
  }
  if (stage == FlameStage.ember) {
    g.write('<ellipse cx="12" cy="18" rx="5" ry="2.4" fill="${p.$2}" opacity=".85"/>'
        '<circle cx="9" cy="16.6" r="1" fill="#FFD27A"/><circle cx="14.5" cy="16" r=".9" fill="#FFD27A"/>');
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$g</svg>';
}
