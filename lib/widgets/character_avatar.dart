// character_avatar.dart -- EXACT copy of the approved canvas characters (16 characters, 2 pages of 8).
// Do not redraw, rescale, re-centre, pad or "improve" anything. Drawing space is 64x64, scaled uniformly by size/64,
// clipped to a circle, with one fixed translate(0, 2) for optical centring. No other transforms.
import 'package:flutter/material.dart';

class AvatarCharacter {
  const AvatarCharacter(this.id, this.bg, this.skin, this.skinShade, this.hair, this.hairHighlight, this.shirt, this.style, {this.accent});
  final String id; final Color bg, skin, skinShade, hair, hairHighlight, shirt; final String style; final Color? accent;
}

const int kCharactersPerPage = 8;
const List<AvatarCharacter> kAvatarCharacters = [
  AvatarCharacter('short', Color(0xFFF6B5A8), Color(0xFFF3CFAE), Color(0xFFE7C2A1), Color(0xFF3A2A22), Color(0xFF6B5F59), Color(0xFF2F4858), 'short'),
  AvatarCharacter('bun', Color(0xFFA8DCB8), Color(0xFFB8825A), Color(0xFFB27C55), Color(0xFF1F1714), Color(0xFF57514F), Color(0xFFF2EDE4), 'bun'),
  AvatarCharacter('long', Color(0xFFB4C7F5), Color(0xFFF3CFAE), Color(0xFFE7C2A1), Color(0xFF7A4A2B), Color(0xFF9B7760), Color(0xFF3B3F66), 'long'),
  AvatarCharacter('cap', Color(0xFFEFD58A), Color(0xFFC68C62), Color(0xFFBE855C), Color(0xFF2A2321), Color(0xFF5F5A58), Color(0xFF3A4A46), 'cap', accent: Color(0xFFE8604C)),
  AvatarCharacter('curly', Color(0xFFD3B8F0), Color(0xFF8D5A3C), Color(0xFF8B583A), Color(0xFF1F1714), Color(0xFF57514F), Color(0xFFF0B65A), 'curly'),
  AvatarCharacter('guy', Color(0xFF9DC4F0), Color(0xFFE2AE86), Color(0xFFD8A47D), Color(0xFF2B2420), Color(0xFF605B58), Color(0xFFF4F1EA), 'guy'),
  AvatarCharacter('beard', Color(0xFFF7C59A), Color(0xFFD9A77C), Color(0xFFD09E74), Color(0xFF2A2321), Color(0xFF5F5A58), Color(0xFF5A7D6A), 'beard'),
  AvatarCharacter('bob', Color(0xFFC9CCD6), Color(0xFFF3CFAE), Color(0xFFE7C2A1), Color(0xFFB5532D), Color(0xFFC87E62), Color(0xFF8A5A7A), 'bob'),
  AvatarCharacter('beanie', Color(0xFFFFD27D), Color(0xFFF1C7A3), Color(0xFFE5BA97), Color(0xFF3A2A22), Color(0xFF6B5F59), Color(0xFFE0674F), 'beanie', accent: Color(0xFF3F4D6B)),
  AvatarCharacter('phones', Color(0xFFA7E3D2), Color(0xFFA8714B), Color(0xFFA36D48), Color(0xFF1F1714), Color(0xFF57514F), Color(0xFF35405A), 'phones', accent: Color(0xFFF4A091)),
  AvatarCharacter('puff', Color(0xFFF5B8D0), Color(0xFF7A4B30), Color(0xFF7A4B2F), Color(0xFF1F1714), Color(0xFF57514F), Color(0xFFF2EDE4), 'puff'),
  AvatarCharacter('bucket', Color(0xFFCBD7F2), Color(0xFFE3B48E), Color(0xFFD8A984), Color(0xFF2A2321), Color(0xFF5F5A58), Color(0xFF4B5563), 'bucket', accent: Color(0xFF6B8F71)),
  AvatarCharacter('shades', Color(0xFFFFC6A8), Color(0xFFF1C7A3), Color(0xFFE5BA97), Color(0xFF3A2A22), Color(0xFF6B5F59), Color(0xFF5B7FA6), 'shades', accent: Color(0xFF2A2321)),
  AvatarCharacter('buns', Color(0xFFD9C8F5), Color(0xFFD49A74), Color(0xFFCB926D), Color(0xFF2A2321), Color(0xFF5F5A58), Color(0xFFF0B65A), 'buns'),
  AvatarCharacter('band', Color(0xFFB7E4A5), Color(0xFFF6D8BD), Color(0xFFEACAAE), Color(0xFF8A4B2A), Color(0xFFA7785F), Color(0xFF3B3F66), 'band', accent: Color(0xFFF4A091)),
  AvatarCharacter('wavy', Color(0xFFF7D3A0), Color(0xFFB8825A), Color(0xFFB27C55), Color(0xFF4A2E1F), Color(0xFF776257), Color(0xFF7C5A8A), 'wavy'),
];
int get kCharacterPageCount => (kAvatarCharacters.length / kCharactersPerPage).ceil();

const _ha = 'M21.4 26 C20.8 17 26 13.5 32 13.5 C38 13.5 43.2 17 42.6 26 C40.6 22 36.8 20.2 32 20.2 C27.2 20.2 23.4 22 21.4 26 Z';
const _guy = 'M21 26.5 C20.4 16.6 25.6 12.6 32.2 12.6 C38.6 12.6 43.6 16.4 43 26.5 C41.4 22.4 38.4 19.6 34.8 18.8 C31.4 18 27.4 18.4 24.4 20.6 C22.6 22 21.6 24 21 26.5 Z';
const _lb = 'M20.6 27 C20 16 25 12.5 32 12.5 C39 12.5 44 16 43.4 27 L44.2 43 L38.4 43 L38.4 31 L25.6 31 L25.6 43 L19.8 43 Z';
const _lf = 'M21.8 26 C23.6 19 28 17 32 17 C36 17 40.4 19 42.2 26 C39.6 23.2 36 21.6 32 21.6 C28 21.6 24.4 23.2 21.8 26 Z';
const _cap = 'M21.2 25 C21.2 16.5 26 13 32 13 C38 13 42.8 16.5 42.8 25 Z';
const _beard = 'M21.8 29.5 C22 38.5 26.5 42.2 32 42.2 C37.5 42.2 42 38.5 42.2 29.5 C40.4 33.8 36.8 35 32 35 C27.2 35 23.6 33.8 21.8 29.5 Z';
const _bb = 'M20.8 28 C20.2 16.5 25 12.8 32 12.8 C39 12.8 43.8 16.5 43.2 28 L43.2 37 Q43.2 39.4 40.8 39 L38.4 38.6 L38.4 31 L25.6 31 L25.6 38.6 L23.2 39 Q20.8 39.4 20.8 37 Z';
const _bf = 'M21.8 26.5 C22.6 19.2 27 16.6 32 16.6 C37 16.6 41.4 19.2 42.2 26.5 C39 22.8 35.6 21.4 32 21.4 C28.4 21.4 25 22.8 21.8 26.5 Z';
const _shirt = 'M8 64 C8 52 19 45.5 32 45.5 C45 45.5 56 52 56 64 Z';
const _neck = 'M28 33 H36 V45 Q36.4 46.2 37.6 46.8 Q32 54.5 26.4 46.8 Q27.6 46.2 28 45 Z';
const _nsh = 'M28 36.4 Q32 41.2 36 36.4 V33 H28 Z';
const _browl = 'M26.2 24.6 Q28 23.6 29.8 24.4';
const _browr = 'M34.2 24.4 Q36 23.6 37.8 24.6';
const _nose = 'M31.2 30.4 Q32 31.3 32.8 30.4';
const _mouth = 'M29.2 32.6 Q32 35.2 34.8 32.6';
const _mouthb = 'M30 32.8 Q32 34.6 34 32.8';
const _hl = 'M25.4 18.8 Q29 16.2 33.4 16.6';
const _beanie = 'M21 25 C21 15.5 26 12 32 12 C38 12 43 15.5 43 25 Z';
const _bcrown = 'M22 24 C22 17 26.5 14.5 32 14.5 C37.5 14.5 42 17 42 24 Z';
const _brim = 'M17.5 25 C17.5 22.8 24 22.4 32 22.4 C40 22.4 46.5 22.8 46.5 25 C46.5 27.3 40 27.8 32 27.8 C24 27.8 17.5 27.3 17.5 25 Z';
const _pufff = 'M22.4 25.5 C23.4 20.5 27.4 18.6 32 18.6 C36.6 18.6 40.6 20.5 41.6 25.5 C39 22.6 35.8 21.6 32 21.6 C28.2 21.6 25 22.6 22.4 25.5 Z';
const _wb = 'M19.5 28 C18.5 15 25 11.5 32 11.5 C39 11.5 45.5 15 44.5 28 C45.5 34 45 40 42 44 L22 44 C19 40 18.5 34 19.5 28 Z';
const _wf = 'M21.5 27 C21 19 26 15.5 32 15.5 C38 15.5 43 19 42.5 27 C40 21.5 36 19.5 32 19.5 C28 19.5 24 21.5 21.5 27 Z';
const _ph = 'M21.4 27 C21 14.6 43 14.6 42.6 27';
const _hood = 'M21.5 47 C21.5 38.5 26 35.4 32 35.4 C38 35.4 42.5 38.5 42.5 47 Z';
const _curls = [Offset(22.4, 24.2), Offset(26.6, 17.8), Offset(32, 15.6), Offset(37.4, 17.8), Offset(41.6, 24.2)];
const _bStyles = {'beanie', 'phones', 'puff', 'bucket', 'shades', 'buns', 'band', 'wavy'};
const _hlStyles = {'short', 'bun', 'guy', 'beard', 'bob', 'long', 'phones', 'shades', 'buns', 'band', 'wavy'};

Path _p(String d) {
  final path = Path();
  final t = RegExp(r'[MLHVCQZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0; double x = 0, y = 0; var cmd = '';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp(r'[A-Z]').hasMatch(t[i])) cmd = t[i++];
    switch (cmd) {
      case 'M': x = n(); y = n(); path.moveTo(x, y); cmd = 'L'; break;
      case 'L': x = n(); y = n(); path.lineTo(x, y); break;
      case 'H': x = n(); path.lineTo(x, y); break;
      case 'V': y = n(); path.lineTo(x, y); break;
      case 'C': { final a = n(), b = n(), c = n(), e = n(), f = n(), g = n(); path.cubicTo(a, b, c, e, f, g); x = f; y = g; break; }
      case 'Q': { final a = n(), b = n(), c = n(), e = n(); path.quadraticBezierTo(a, b, c, e); x = c; y = e; break; }
      case 'Z': path.close(); break;
    }
  }
  return path;
}

class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({super.key, required this.index, this.size = 64});
  final int index; final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _CharacterPainter(kAvatarCharacters[index % kAvatarCharacters.length])));
}

class _CharacterPainter extends CustomPainter {
  _CharacterPainter(this.c);
  final AvatarCharacter c;
  Paint _f(Color col, [double o = 1]) => Paint()..color = col.withOpacity(o)..style = PaintingStyle.fill;
  Paint _s(Color col, double w, [double o = 1]) => Paint()..color = col.withOpacity(o)..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round;
  Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  void _rr(Canvas cv, double x, double y, double w, double h, double r, Paint p) => cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);

  @override
  void paint(Canvas canvas, Size size) {
    const dark = Color(0xFF2A2321);
    final st = c.style; final b = _bStyles.contains(st);
    canvas.save();
    canvas.scale(size.width / 64.0);
    canvas.drawCircle(const Offset(32, 32), 32, _f(c.bg));
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(32, 32), radius: 32)));
    canvas.translate(0, 2); // fixed optical centring; do not change
    canvas.drawPath(_p(_shirt), _f(c.shirt));
    if (b) {
      canvas.drawPath(_p(_hood), _f(_mix(c.shirt, Colors.black, .14)));
      canvas.drawPath(_p('M29.4 49.5 V55 M34.6 49.5 V55'), _s(_mix(c.shirt, Colors.white, .45), 1.1));
    }
    // back layer
    if (st == 'bun') canvas.drawCircle(const Offset(32, 11.5), 4.6, _f(c.hair));
    if (st == 'long') canvas.drawPath(_p(_lb), _f(c.hair));
    if (st == 'bob') canvas.drawPath(_p(_bb), _f(c.hair));
    if (st == 'curly') for (final o in _curls) canvas.drawCircle(o, 5, _f(c.hair));
    if (st == 'puff') canvas.drawCircle(const Offset(32, 19.8), 12.2, _f(c.hair));
    if (st == 'buns') { canvas.drawCircle(const Offset(22.6, 15.4), 4.4, _f(c.hair)); canvas.drawCircle(const Offset(41.4, 15.4), 4.4, _f(c.hair)); }
    if (st == 'wavy') canvas.drawPath(_p(_wb), _f(c.hair));
    // neck + V collar as ONE connected shape, then chin shadow
    canvas.drawPath(_p(_neck), _f(c.skinShade));
    canvas.drawPath(_p(_nsh), _f(Colors.black, .08));
    canvas.drawCircle(const Offset(21.9, 28.5), 2.3, _f(c.skin));
    canvas.drawCircle(const Offset(42.1, 28.5), 2.3, _f(c.skin));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 27), width: 20.4, height: 22), _f(c.skin));
    if (st == 'beard') canvas.drawPath(_p(_beard), _f(c.hair));
    if (!b) {
      if (st != 'beard') {
        canvas.drawCircle(const Offset(25.3, 31.8), 2, _f(const Color(0xFFEF8A80), .35));
        canvas.drawCircle(const Offset(38.7, 31.8), 2, _f(const Color(0xFFEF8A80), .35));
      }
      canvas.drawCircle(const Offset(28.2, 28), 1.4, _f(dark));
      canvas.drawCircle(const Offset(35.8, 28), 1.4, _f(dark));
      canvas.drawCircle(const Offset(28.6, 27.5), .45, _f(Colors.white));
      canvas.drawCircle(const Offset(36.2, 27.5), .45, _f(Colors.white));
      canvas.drawPath(_p(_browl), _s(c.hair, 1));
      canvas.drawPath(_p(_browr), _s(c.hair, 1));
      canvas.drawPath(_p(_nose), _s(const Color(0xFF784628), 1.1, .55));
      canvas.drawPath(_p(_mouth), _s(st == 'beard' ? const Color(0xFFF7E3D0) : dark, 1.3));
    } else {
      canvas.drawOval(Rect.fromCenter(center: const Offset(28.4, 28.2), width: 1.8, height: 3), _f(dark));
      canvas.drawOval(Rect.fromCenter(center: const Offset(35.6, 28.2), width: 1.8, height: 3), _f(dark));
      canvas.drawPath(_p(_mouthb), _s(dark, 1.2));
    }
    // front hair
    const fr = {'short': _ha, 'bun': _ha, 'beard': _ha, 'phones': _ha, 'shades': _ha, 'buns': _ha, 'band': _ha, 'guy': _guy, 'long': _lf, 'bob': _bf, 'wavy': _wf, 'puff': _pufff};
    if (fr.containsKey(st)) canvas.drawPath(_p(fr[st]!), _f(c.hair));
    if (_hlStyles.contains(st)) canvas.drawPath(_p(_hl), _s(c.hairHighlight, 1.1, .6));
    // accessories
    final ac = c.accent;
    if (st == 'cap') { canvas.drawPath(_p(_cap), _f(ac!)); _rr(canvas, 22, 23.6, 20, 3.2, 1.6, _f(ac)); canvas.drawCircle(const Offset(32, 13), 1.2, _f(ac)); }
    if (st == 'beanie') { canvas.drawPath(_p(_beanie), _f(ac!)); _rr(canvas, 20.5, 22.5, 23, 4.2, 2.1, _f(_mix(ac, Colors.black, .12))); }
    if (st == 'bucket') { canvas.drawPath(_p(_bcrown), _f(ac!)); canvas.drawPath(_p(_brim), _f(_mix(ac, Colors.black, .1))); }
    if (st == 'shades') { _rr(canvas, 24.4, 25.9, 6.8, 4.6, 2.3, _f(ac!)); _rr(canvas, 32.8, 25.9, 6.8, 4.6, 2.3, _f(ac)); canvas.drawLine(const Offset(31.2, 27.4), const Offset(32.8, 27.4), _s(ac, 1.1)); }
    if (st == 'band') _rr(canvas, 21, 21, 22, 3.6, 1.8, _f(ac!));
    if (st == 'phones') { canvas.drawPath(_p(_ph), _s(ac!, 2.2)); _rr(canvas, 19.4, 25, 4, 7.2, 2, _f(ac)); _rr(canvas, 40.6, 25, 4, 7.2, 2, _f(ac)); }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _CharacterPainter old) => old.c != c;
}
