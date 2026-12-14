// حرب — لعبة حرب 2D من فوق. المشروع كله في ملف Dart واحد.
//
// مفيش أي ملف Dart تاني في lib/، ومفيش part/part-of: كل حاجة هنا.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

// ======================================================================
// game/models
// ======================================================================

const double kTau = math.pi * 2;

double rand2(math.Random r, double a, double b) => a + r.nextDouble() * (b - a);
int randInt(math.Random r, int a, int b) => a + r.nextInt(b - a + 1);
double clampD(double v, double a, double b) => v < a ? a : (v > b ? b : v);
double lerpD(double a, double b, double t) => a + (b - a) * t;

double hypot2(double a, double b) => math.sqrt(a * a + b * b);

double distance(double x1, double y1, double x2, double y2) {
  final dx = x1 - x2;
  final dy = y1 - y2;
  return math.sqrt(dx * dx + dy * dy);
}

/// Anything the world can collide and move: the player and the enemies.
abstract class Movable {
  double get x;
  set x(double value);
  double get y;
  set y(double value);
  double get r;
}

double angDiff(double a, double b) {
  var d = (a - b) % kTau;
  if (d > math.pi) d -= kTau;
  if (d < -math.pi) d += kTau;
  return d;
}

double lerpAngle(double a, double b, double t) => a + angDiff(b, a) * t;

enum GameMode { welcome, playing, paused, gameOver }

enum EnemyKind { grunt, scout, heavy, sniper }

class Player implements Movable {
  Player({required this.x, required this.y});

  @override
  double x;
  @override
  double y;
  @override
  double r = 13;
  double hp = 100;
  double maxHp = 100;
  double aim = -math.pi / 2;
  double fireCd = 0;
  double reloadT = 0;
  double nadeCd = 0;
  double walk = 0;
  double muzzle = 0;
  double hurt = 0;
  double vx = 0;
  double vy = 0;
  double recoil = 0;
  int ammo = 30;
  int mag = 30;

  bool get alive => hp > 0;
  bool get reloading => reloadT > 0;
}

class Enemy implements Movable {
  Enemy({
    required this.kind,
    required this.x,
    required this.y,
    required this.hp,
    required this.spd,
  }) : maxHp = hp,
       aim = 0,
       fireCd = 0.6,
       walk = 0;

  final EnemyKind kind;
  @override
  double x;
  @override
  double y;
  @override
  double r = 12;
  double hp;
  final double maxHp;
  double spd;
  double aim;
  double fireCd;
  double walk;
  double muzzle = 0;
  double hurt = 0;
  double stuck = 0;
  double escapeT = 0;
  double burstT = 0;
  int burstLeft = 0;
  int escapeDir = 1;
  bool los = true;
  bool dying = false;

  bool get alive => hp > 0;

  double get preferredRange => switch (kind) {
    EnemyKind.grunt => 190,
    EnemyKind.scout => 92,
    EnemyKind.heavy => 240,
    EnemyKind.sniper => 430,
  };
}

class Bullet {
  Bullet({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.dmg,
    required this.fromPlayer,
    required this.color,
    required this.width,
    this.life = 1.6,
  });

  double x;
  double y;
  double vx;
  double vy;
  double dmg;
  double life;
  final bool fromPlayer;
  final Color color;
  final double width;
}

class Grenade {
  Grenade({required this.x, required this.y, required this.vx, required this.vy});

  double x;
  double y;
  double vx;
  double vy;
  double fuse = 1.05;
  double spin = 0;
}

class Particle {
  Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.color,
    required this.size,
    this.drag = 3,
  }) : max = life;

  double x;
  double y;
  double vx;
  double vy;
  double life;
  final double max;
  final Color color;
  final double size;
  final double drag;
}

class Smoke {
  Smoke({required this.x, required this.y, required this.life, required this.size});

  double x;
  double y;
  double life;
  final double max = 0.9;
  double size;
}

class Pickup {
  Pickup({required this.x, required this.y, required this.kind});

  final double x;
  final double y;
  final PickupKind kind;
  double t = 0;
}

enum PickupKind { health, ammo }

class Decal {
  Decal({required this.x, required this.y, required this.r, required this.color});

  final double x;
  final double y;
  final double r;
  final Color color;
}

class GameBanner {
  GameBanner(this.text, {this.duration = 1.9}) : t = duration;

  final String text;
  double t;
  final double duration;
}

class Shockwave {
  Shockwave({required this.x, required this.y, required this.maxRadius});

  final double x;
  final double y;
  final double maxRadius;
  double t = 0;
  static const double duration = 0.45;
}

/// Floating score / hit text that rises and fades.
class FloatText {
  FloatText({required this.x, required this.y, required this.text, required this.color});

  final double x;
  final double y;
  final String text;
  final Color color;
  double t = 0;
  static const double duration = 0.85;
}

// ======================================================================
// game/world
// ======================================================================

/// What occupies a city block.
enum BlockKind { buildings, park, lot, plaza }

class BlockInfo {
  BlockInfo(this.rect, this.kind, this.tint);
  final Rect rect;
  final BlockKind kind;
  final Color tint;
}

enum PropKind { car, tree, planter, crate, fountain, bench, lamp }

class Prop {
  Prop({
    required this.rect,
    required this.kind,
    required this.color,
    this.rot = 0,
    this.solid = true,
  });

  final Rect rect;
  final PropKind kind;
  final Color color;
  final double rot;
  final bool solid;
}

class Building {
  Building({
    required this.rect,
    required this.base,
    required this.roof,
    required this.windows,
    required this.units,
    required this.style,
    required this.litSeed,
  });

  final Rect rect;
  final Color base;
  final Color roof;
  final List<Rect> windows;
  final List<Rect> units;
  final int style;
  final double litSeed;
}

/// The generated city: blocks, buildings, street props and the collision index.
class CityWorld {
  CityWorld._({
    required this.blocks,
    required this.buildings,
    required this.props,
    required this.spawn,
  }) {
    _index();
  }

  static const int grid = 12;
  static const double cell = 340;
  static const double roadW = 112;
  static const double size = grid * cell;
  static const double _bucket = 170;

  final List<BlockInfo> blocks;
  final List<Building> buildings;
  final List<Prop> props;
  final Offset spawn;

  final List<Rect> _solids = <Rect>[];
  final Map<int, List<Rect>> _solidIndex = <int, List<Rect>>{};
  final Map<int, List<Building>> _buildingIndex = <int, List<Building>>{};

  static const List<Color> _facades = <Color>[
    Color(0xFF7A6552),
    Color(0xFF6B6E7C),
    Color(0xFF8A7A5E),
    Color(0xFF5E6E66),
    Color(0xFF8C6E58),
    Color(0xFF6A5F70),
    Color(0xFF7C6146),
    Color(0xFF586575),
    Color(0xFF75604F),
    Color(0xFF666F73),
    Color(0xFF8B7C63),
    Color(0xFF5B6469),
  ];

  static const List<Color> _carColors = <Color>[
    Color(0xFF9C4038),
    Color(0xFF34517E),
    Color(0xFF3F6B4A),
    Color(0xFF8F7C3A),
    Color(0xFF6E7280),
    Color(0xFF7A3F6B),
    Color(0xFF9DA2AA),
    Color(0xFF2F5F63),
  ];

  static CityWorld generate({int seed = 7}) {
    final rnd = math.Random(seed);
    final blocks = <BlockInfo>[];
    final buildings = <Building>[];
    final props = <Prop>[];

    for (var i = 0; i < grid; i++) {
      for (var j = 0; j < grid; j++) {
        final inner = Rect.fromLTWH(
          i * cell + roadW / 2,
          j * cell + roadW / 2,
          cell - roadW,
          cell - roadW,
        );
        final roll = rnd.nextDouble();
        // Centre block stays open so the player always spawns in a plaza.
        final isCentre = (i - grid ~/ 2).abs() <= 1 && (j - grid ~/ 2).abs() <= 1;
        final kind = isCentre
            ? (roll < 0.5 ? BlockKind.plaza : BlockKind.buildings)
            : roll < 0.60
            ? BlockKind.buildings
            : roll < 0.75
            ? BlockKind.park
            : roll < 0.88
            ? BlockKind.lot
            : BlockKind.plaza;
        final tint = kind == BlockKind.park
            ? Color.lerp(const Color(0xFF3E5B3A), const Color(0xFF4E6B41), rnd.nextDouble())!
            : const Color(0x00000000);
        blocks.add(BlockInfo(inner, kind, tint));

        switch (kind) {
          case BlockKind.buildings:
            _buildBlock(rnd, inner, buildings);
          case BlockKind.park:
            _parkBlock(rnd, inner, props);
          case BlockKind.lot:
            _lotBlock(rnd, inner, props);
          case BlockKind.plaza:
            _plazaBlock(rnd, inner, props);
        }
      }
    }

    // Parked cars along the avenues.
    for (var k = 1; k < grid; k++) {
      for (var t = 0; t < 4; t++) {
        if (rnd.nextDouble() < 0.45) {
          final lane = rnd.nextBool() ? -30.0 : 30.0;
          final y = rand2(rnd, 90, size - 120);
          props.add(
            Prop(
              rect: Rect.fromLTWH(k * cell + lane - 12, y, 24, 48),
              kind: PropKind.car,
              color: _carColors[randInt(rnd, 0, _carColors.length - 1)],
              rot: rnd.nextBool() ? 0 : math.pi,
            ),
          );
        }
        if (rnd.nextDouble() < 0.45) {
          final lane = rnd.nextBool() ? -30.0 : 30.0;
          final x = rand2(rnd, 90, size - 120);
          props.add(
            Prop(
              rect: Rect.fromLTWH(x, k * cell + lane - 12, 48, 24),
              kind: PropKind.car,
              color: _carColors[randInt(rnd, 0, _carColors.length - 1)],
              rot: math.pi / 2,
            ),
          );
        }
      }
    }

    final spawnPoint = Offset(size / 2, size / 2);
    // Keep the spawn plaza clear.
    buildings.removeWhere((b) => (b.rect.center - spawnPoint).distance < 190);
    props.removeWhere((p) => (p.rect.center - spawnPoint).distance < 150);

    return CityWorld._(
      blocks: blocks,
      buildings: buildings,
      props: props,
      spawn: spawnPoint,
    );
  }

  static void _buildBlock(math.Random rnd, Rect inner, List<Building> out) {
    final pad = 6.0;
    final r = inner.deflate(pad);
    final style = rnd.nextDouble();
    final baseA = _facades[randInt(rnd, 0, _facades.length - 1)];
    final baseB = _facades[randInt(rnd, 0, _facades.length - 1)];

    void add(Rect rect, Color color) {
      if (rect.width < 26 || rect.height < 26) return;
      out.add(_makeBuilding(rnd, rect, color));
    }

    if (style < 0.30) {
      // Two buildings stacked, alley between.
      final h1 = r.height * rand2(rnd, 0.38, 0.54);
      add(Rect.fromLTWH(r.left, r.top, r.width, h1 - 10), baseA);
      add(
        Rect.fromLTWH(r.left + rand2(rnd, 0, 14), r.top + h1 + 12, r.width - rand2(rnd, 0, 20), r.height - h1 - 22),
        baseB,
      );
    } else if (style < 0.60) {
      final w1 = r.width * rand2(rnd, 0.38, 0.56);
      add(Rect.fromLTWH(r.left, r.top, w1 - 10, r.height), baseA);
      add(
        Rect.fromLTWH(r.left + w1 + 12, r.top + rand2(rnd, 0, 14), r.width - w1 - 22, r.height - rand2(rnd, 0, 18)),
        baseB,
      );
    } else if (style < 0.82) {
      // Quad: four small buildings around a courtyard.
      final w1 = r.width * 0.46;
      final h1 = r.height * 0.46;
      add(Rect.fromLTWH(r.left, r.top, w1 - 8, h1 - 8), baseA);
      add(Rect.fromLTWH(r.left + w1 + 8, r.top, r.width - w1 - 8, h1 - 8), baseB);
      add(Rect.fromLTWH(r.left, r.top + h1 + 8, w1 - 8, r.height - h1 - 8), baseB);
      add(Rect.fromLTWH(r.left + w1 + 8, r.top + h1 + 8, r.width - w1 - 8, r.height - h1 - 8), baseA);
    } else {
      add(r, baseA);
      if (rnd.nextBool()) {
        add(
          Rect.fromLTWH(r.left + r.width * 0.6, r.top + r.height * 0.6, r.width * 0.34, r.height * 0.34),
          baseB,
        );
      }
    }
  }

  static Building _makeBuilding(math.Random rnd, Rect rect, Color base) {
    final style = randInt(rnd, 0, 2);
    final roof = Color.lerp(base, const Color(0xFF2A2A2E), 0.20)!;
    final windows = <Rect>[];
    final units = <Rect>[];

    // Facade window grid along the long edges.
    const winW = 9.0;
    const winH = 7.0;
    final cols = ((rect.width - 16) / 17).floor();
    final rows = ((rect.height - 16) / 15).floor();
    if (cols > 0 && rows > 0 && rect.width > 34 && rect.height > 34) {
      final stepX = (rect.width - 14) / cols;
      final stepY = (rect.height - 14) / rows;
      for (var c = 0; c < cols; c++) {
        for (var r = 0; r < rows; r++) {
          if (rnd.nextDouble() < 0.18) continue;
          windows.add(
            Rect.fromLTWH(
              rect.left + 7 + c * stepX + (stepX - winW) / 2,
              rect.top + 7 + r * stepY + (stepY - winH) / 2,
              winW,
              winH,
            ),
          );
        }
      }
    }
    final unitCount = randInt(rnd, 1, 3);
    for (var u = 0; u < unitCount; u++) {
      final s = rand2(rnd, 12, 22);
      if (rect.width < s + 20 || rect.height < s + 20) continue;
      units.add(
        Rect.fromLTWH(
          rand2(rnd, rect.left + 8, rect.right - s - 8),
          rand2(rnd, rect.top + 8, rect.bottom - s - 8),
          s,
          s,
        ),
      );
    }

    return Building(
      rect: rect,
      base: base,
      roof: roof,
      windows: windows,
      units: units,
      style: style,
      litSeed: rnd.nextDouble(),
    );
  }

  static void _parkBlock(math.Random rnd, Rect inner, List<Prop> out) {
    final r = inner.deflate(4);
    out.add(
      Prop(
        rect: Rect.fromLTWH(r.left + r.width * 0.42, r.top + r.height * 0.42, 26, 26),
        kind: PropKind.fountain,
        color: const Color(0xFF4E6B7A),
        solid: true,
      ),
    );
    final trees = randInt(rnd, 5, 8);
    for (var i = 0; i < trees; i++) {
      final s = rand2(rnd, 20, 28);
      out.add(
        Prop(
          rect: Rect.fromLTWH(
            rand2(rnd, r.left + 14, r.right - s - 14),
            rand2(rnd, r.top + 14, r.bottom - s - 14),
            s,
            s,
          ),
          kind: PropKind.tree,
          color: Color.lerp(const Color(0xFF2F5233), const Color(0xFF46703F), rnd.nextDouble())!,
        ),
      );
    }
    for (var i = 0; i < 2; i++) {
      out.add(
        Prop(
          rect: Rect.fromLTWH(
            rand2(rnd, r.left + 20, r.right - 60),
            rand2(rnd, r.top + 20, r.bottom - 30),
            40,
            12,
          ),
          kind: PropKind.bench,
          color: const Color(0xFF7A5A3C),
          solid: false,
        ),
      );
    }
  }

  static void _lotBlock(math.Random rnd, Rect inner, List<Prop> out) {
    final r = inner.deflate(10);
    for (var i = 0; i < 3; i++) {
      final y = r.top + 16 + i * (r.height - 30) / 3;
      for (var c = 0; c < 3; c++) {
        if (rnd.nextDouble() < 0.42) continue;
        final x = r.left + 14 + c * (r.width - 34) / 3;
        out.add(
          Prop(
            rect: Rect.fromLTWH(x, y, 24, 46),
            kind: PropKind.car,
            color: _carColors[randInt(rnd, 0, _carColors.length - 1)],
            rot: rnd.nextDouble() < 0.5 ? 0 : math.pi,
          ),
        );
      }
    }
    for (var i = 0; i < 2; i++) {
      out.add(
        Prop(
          rect: Rect.fromLTWH(rand2(rnd, r.left + 10, r.right - 30), rand2(rnd, r.top + 10, r.bottom - 30), 20, 20),
          kind: PropKind.crate,
          color: const Color(0xFF7A6440),
        ),
      );
    }
  }

  static void _plazaBlock(math.Random rnd, Rect inner, List<Prop> out) {
    final r = inner.deflate(8);
    final cx = r.center.dx;
    final cy = r.center.dy;
    out.add(
      Prop(
        rect: Rect.fromLTWH(cx - 34, cy - 34, 68, 68),
        kind: PropKind.fountain,
        color: const Color(0xFF4C6E80),
      ),
    );
    for (var i = 0; i < 4; i++) {
      final ang = i * math.pi / 2 + math.pi / 4;
      out.add(
        Prop(
          rect: Rect.fromLTWH(cx + math.cos(ang) * 78 - 11, cy + math.sin(ang) * 78 - 11, 22, 22),
          kind: PropKind.planter,
          color: const Color(0xFF55674A),
        ),
      );
    }
    for (var i = 0; i < 3; i++) {
      out.add(
        Prop(
          rect: Rect.fromLTWH(rand2(rnd, r.left + 6, r.right - 20), rand2(rnd, r.top + 6, r.bottom - 20), 14, 14),
          kind: PropKind.crate,
          color: const Color(0xFF6E6250),
        ),
      );
    }
  }

  void _index() {
    _solids.clear();
    _solidIndex.clear();
    _buildingIndex.clear();
    for (final b in buildings) {
      _solids.add(b.rect);
      _addToIndex(_buildingIndex, b.rect, b);
    }
    for (final p in props) {
      if (p.solid) _solids.add(p.rect);
    }
    for (final s in _solids) {
      _addRectToSolidIndex(s);
    }
  }

  int _key(double x, double y) {
    final bx = (x / _bucket).floor();
    final by = (y / _bucket).floor();
    return bx * 10000 + by;
  }

  void _addToIndex<T>(Map<int, List<T>> map, Rect r, T value) {
    final x0 = (r.left / _bucket).floor();
    final x1 = (r.right / _bucket).floor();
    final y0 = (r.top / _bucket).floor();
    final y1 = (r.bottom / _bucket).floor();
    for (var x = x0; x <= x1; x++) {
      for (var y = y0; y <= y1; y++) {
        map.putIfAbsent(x * 10000 + y, () => <T>[]).add(value);
      }
    }
  }

  void _addRectToSolidIndex(Rect r) {
    final x0 = (r.left / _bucket).floor();
    final x1 = (r.right / _bucket).floor();
    final y0 = (r.top / _bucket).floor();
    final y1 = (r.bottom / _bucket).floor();
    for (var x = x0; x <= x1; x++) {
      for (var y = y0; y <= y1; y++) {
        _solidIndex.putIfAbsent(x * 10000 + y, () => <Rect>[]).add(r);
      }
    }
  }

  /// True when a circle of [r] at (x, y) overlaps the world edge or a solid.
  bool blocked(double x, double y, double r) {
    if (x - r < 0 || y - r < 0 || x + r > size || y + r > size) return true;
    final list = _solidIndex[_key(x, y)];
    if (list == null) return false;
    for (final s in list) {
      if (x + r > s.left && x - r < s.right && y + r > s.top && y - r < s.bottom) return true;
    }
    return false;
  }

  /// True when a point lands inside a solid (bullet impact test).
  bool pointBlocked(double x, double y) {
    if (x < 0 || y < 0 || x > size || y > size) return true;
    final list = _solidIndex[_key(x, y)];
    if (list == null) return false;
    for (final s in list) {
      if (x > s.left && x < s.right && y > s.top && y < s.bottom) return true;
    }
    return false;
  }

  /// Line of sight between two points, blocked by buildings only.
  bool hasLineOfSight(double x1, double y1, double x2, double y2) {
    final bbox = Rect.fromLTRB(
      math.min(x1, x2),
      math.min(y1, y2),
      math.max(x1, x2),
      math.max(y1, y2),
    );
    final seen = <Building>{};
    final x0 = (bbox.left / _bucket).floor();
    final x1b = (bbox.right / _bucket).floor();
    final y0 = (bbox.top / _bucket).floor();
    final y1b = (bbox.bottom / _bucket).floor();
    for (var x = x0; x <= x1b; x++) {
      for (var y = y0; y <= y1b; y++) {
        final list = _buildingIndex[x * 10000 + y];
        if (list == null) continue;
        for (final b in list) {
          if (!seen.add(b)) continue;
          if (_segRect(x1, y1, x2, y2, b.rect)) return false;
        }
      }
    }
    return true;
  }

  static bool _segRect(double x1, double y1, double x2, double y2, Rect r) {
    var t0 = 0.0;
    var t1 = 1.0;
    final dx = x2 - x1;
    final dy = y2 - y1;
    final p = <double>[-dx, dx, -dy, dy];
    final q = <double>[x1 - r.left, r.right - x1, y1 - r.top, r.bottom - y1];
    for (var i = 0; i < 4; i++) {
      if (p[i] == 0) {
        if (q[i] < 0) return false;
      } else {
        final t = q[i] / p[i];
        if (p[i] < 0) {
          if (t > t1) return false;
          if (t > t0) t0 = t;
        } else {
          if (t < t0) return false;
          if (t < t1) t1 = t;
        }
      }
    }
    return true;
  }
}

// ======================================================================
// game/sprites
// ======================================================================

/// Hand-drawn sprites, all built from paths so they stay crisp at any zoom.
class Sprites {
  static final Paint _fill = Paint()..isAntiAlias = true;
  static final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke;

  static void shadow(Canvas c, double x, double y, double rx, double ry, {double alpha = 0.34}) {
    _fill
      ..shader = null
      ..color = Color.fromRGBO(0, 0, 0, alpha);
    c.drawOval(Rect.fromCenter(center: Offset(x + 3, y + 5), width: rx * 2, height: ry * 2), _fill);
  }

  static void character(
    Canvas c, {
    required double x,
    required double y,
    required double ang,
    required double walk,
    required Color shirt,
    required Color pants,
    required Color skin,
    required bool isPlayer,
    double muzzle = 0,
    bool hurt = false,
    double scale = 1.16,
    double recoil = 0,
  }) {
    shadow(c, x, y, 15, 12, alpha: 0.36);
    c.save();
    c.translate(x, y);
    c.scale(scale);
    c.rotate(ang);

    final swing = math.sin(walk) * 4.6;
    // Legs.
    _fill.color = pants;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-15, -9 + swing, 14, 7), const Radius.circular(3.4)),
      _fill,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-15, 2 - swing, 14, 7), const Radius.circular(3.4)),
      _fill,
    );
    _fill.color = Color.lerp(pants, const Color(0xFF000000), 0.35)!;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-16, -9.5 + swing, 5, 8), const Radius.circular(2.4)),
      _fill,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-16, 1.5 - swing, 5, 8), const Radius.circular(2.4)),
      _fill,
    );

    // Torso with a light-from-above-left gradient.
    final torsoRect = Rect.fromCenter(center: Offset(-1, 0), width: 19, height: 23);
    _fill.shader = ui.Gradient.radial(
      Offset(-5, -6),
      16,
      <Color>[
        Color.lerp(hurt ? const Color(0xFFFFD7D2) : shirt, const Color(0xFFFFFFFF), 0.30)!,
        hurt ? const Color(0xFFFFB4AA) : shirt,
        Color.lerp(shirt, const Color(0xFF000000), 0.35)!,
      ],
      <double>[0, 0.55, 1],
    );
    c.drawOval(torsoRect, _fill);
    _fill.shader = null;
    _stroke
      ..color = const Color(0x66000000)
      ..strokeWidth = 1.6;
    c.drawOval(torsoRect, _stroke);

    // Shoulders / vest straps.
    _fill.color = Color.lerp(shirt, const Color(0xFF000000), 0.18)!;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-6, -10.5, 11, 4.4), const Radius.circular(2)),
      _fill,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-6, 6.1, 11, 4.4), const Radius.circular(2)),
      _fill,
    );

    // Arms gripping the weapon.
    _fill.color = Color.lerp(shirt, const Color(0xFF000000), 0.1)!;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(1 - recoil * 2, -9.6, 10, 5.4), const Radius.circular(2.6)),
      _fill,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(1 - recoil * 2, 4.2, 10, 5.4), const Radius.circular(2.6)),
      _fill,
    );

    // Rifle.
    _fill.color = const Color(0xFF23262A);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4 - recoil * 3, -2.7, 19, 5.4),
        const Radius.circular(1.6),
      ),
      _fill,
    );
    _fill.color = const Color(0xFF3A3F45);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(13 - recoil * 3, -4.8, 6, 9.6),
        const Radius.circular(1.6),
      ),
      _fill,
    );
    _fill.color = const Color(0xFF15171A);
    c.drawRect(Rect.fromLTWH(19 - recoil * 3, -1.4, 7, 2.8), _fill);

    // Head.
    _fill.color = skin;
    c.drawCircle(const Offset(2.6, 0), 5.4, _fill);
    _stroke
      ..color = const Color(0x70000000)
      ..strokeWidth = 1.3;
    c.drawCircle(const Offset(2.6, 0), 5.4, _stroke);
    // Hair on the back edge only, so the face reads as forward.
    _stroke
      ..color = const Color(0xD91A1411)
      ..strokeWidth = 2.8;
    c.drawArc(
      Rect.fromCircle(center: const Offset(2.6, 0), radius: 4.2),
      math.pi * 0.58,
      math.pi * 0.84,
      false,
      _stroke,
    );
    if (isPlayer) {
      // Helmet highlight.
      _stroke
        ..color = const Color(0x8C7EF0A8)
        ..strokeWidth = 1.6;
      c.drawArc(
        Rect.fromCircle(center: const Offset(2.6, 0), radius: 5.4),
        math.pi * 1.15,
        math.pi * 0.7,
        false,
        _stroke,
      );
    }

    if (muzzle > 0) {
      final f = muzzle / 0.06;
      _fill.color = const Color(0xFFFFE07A);
      final flash = Path()
        ..moveTo(26, 0)
        ..lineTo(37, -7.5 * f)
        ..lineTo(41, 0)
        ..lineTo(37, 7.5 * f)
        ..close();
      c.drawPath(flash, _fill);
      _fill.color = const Color(0xF2FFFFFF);
      c.drawCircle(Offset(28, 0), 3.2, _fill);
      _fill.shader = ui.Gradient.radial(Offset(27, 0), 22, <Color>[
          const Color(0x66FFD36B),
          const Color(0x00FFD36B),
        ]);
      c.drawCircle(const Offset(27, 0), 22, _fill);
      _fill.shader = null;
    }

    if (isPlayer) {
      _stroke
        ..color = const Color(0x8C78E6AA)
        ..strokeWidth = 2;
      c.drawCircle(Offset.zero, 16.8, _stroke);
    }
    c.restore();
  }

  static void car(Canvas c, Rect r, Color color, double rot) {
    shadow(c, r.center.dx, r.center.dy, r.width * 0.6, r.height * 0.6, alpha: 0.4);
    c.save();
    c.translate(r.center.dx, r.center.dy);
    c.rotate(rot);
    final rr = Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height);
    _fill.shader = ui.Gradient.linear(
      rr.topLeft,
      rr.bottomRight,
      <Color>[
        Color.lerp(color, const Color(0xFFFFFFFF), 0.22)!,
        color,
        Color.lerp(color, const Color(0xFF000000), 0.35)!,
      ],
      <double>[0, 0.55, 1],
    );
    c.drawRRect(RRect.fromRectAndRadius(rr, const Radius.circular(5)), _fill);
    _fill.shader = null;
    // Windscreen + roof.
    _fill.color = const Color(0x59000000);
    final long = r.width > r.height;
    if (long) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: r.width * 0.34, height: r.height - 8),
          const Radius.circular(3),
        ),
        _fill,
      );
      _fill.color = const Color(0x331E2A33);
      c.drawRect(
        Rect.fromCenter(center: Offset(r.width * 0.22, 0), width: r.width * 0.16, height: r.height - 10),
        _fill,
      );
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: r.width - 8, height: r.height * 0.34),
          const Radius.circular(3),
        ),
        _fill,
      );
    }
    _stroke
      ..color = const Color(0x73000000)
      ..strokeWidth = 1.4;
    c.drawRRect(RRect.fromRectAndRadius(rr, const Radius.circular(5)), _stroke);
    c.restore();
  }

  static void tree(Canvas c, Rect r, Color color) {
    shadow(c, r.center.dx + 4, r.center.dy + 6, r.width * 0.6, r.height * 0.55, alpha: 0.36);
    final centre = r.center;
    _fill.color = const Color(0xFF4A3A28);
    c.drawCircle(centre, r.width * 0.18, _fill);
    _fill.shader = ui.Gradient.radial(
      Offset(centre.dx - r.width * 0.18, centre.dy - r.height * 0.2),
      r.width * 0.7,
      <Color>[
        Color.lerp(color, const Color(0xFFFFFFFF), 0.35)!,
        color,
        Color.lerp(color, const Color(0xFF000000), 0.4)!,
      ],
      <double>[0, 0.6, 1],
    );
    c.drawCircle(centre, r.width * 0.55, _fill);
    _fill.shader = null;
    _fill.color = Color.lerp(color, const Color(0xFFFFFFFF), 0.18)!.withValues(alpha: 0.35);
    c.drawCircle(Offset(centre.dx - r.width * 0.14, centre.dy - r.height * 0.16), r.width * 0.26, _fill);
  }

  static void planter(Canvas c, Rect r, Color color) {
    shadow(c, r.center.dx, r.center.dy, r.width * 0.62, r.height * 0.62, alpha: 0.3);
    _fill.color = const Color(0xFF5B5148);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), _fill);
    _fill.color = color;
    c.drawCircle(r.center, r.width * 0.34, _fill);
  }

  static void crate(Canvas c, Rect r, Color color) {
    shadow(c, r.center.dx, r.center.dy, r.width * 0.6, r.height * 0.6, alpha: 0.3);
    _fill.color = color;
    c.drawRect(r, _fill);
    _stroke
      ..color = const Color(0x59000000)
      ..strokeWidth = 1.4;
    c.drawRect(r.deflate(1), _stroke);
    c.drawLine(r.topLeft, r.bottomRight, _stroke);
    c.drawLine(r.topRight, r.bottomLeft, _stroke);
  }

  static void bench(Canvas c, Rect r) {
    shadow(c, r.center.dx, r.center.dy, r.width * 0.55, r.height * 0.55, alpha: 0.26);
    _fill.color = const Color(0xFF7A5A3C);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2.5)), _fill);
    _fill.color = const Color(0xFF4A3624);
    c.drawRect(Rect.fromLTWH(r.left, r.bottom - 3, r.width, 3), _fill);
  }

  static void fountain(Canvas c, Rect r, Color color, double t) {
    shadow(c, r.center.dx, r.center.dy, r.width * 0.62, r.height * 0.62, alpha: 0.3);
    _fill.color = const Color(0xFF7C7A74);
    c.drawCircle(r.center, r.width * 0.5, _fill);
    _fill.color = const Color(0xFF4E5B62);
    c.drawCircle(r.center, r.width * 0.4, _fill);
    _fill.shader = ui.Gradient.radial(r.center, r.width * 0.4, <Color>[
      Color.lerp(color, const Color(0xFFFFFFFF), 0.5)!,
      color,
    ]);
    c.drawCircle(r.center, r.width * 0.34, _fill);
    _fill.shader = null;
    _fill.color = const Color(0x66FFFFFF);
    final pulse = 0.5 + 0.5 * math.sin(t * 2.2);
    c.drawCircle(r.center, r.width * (0.1 + 0.08 * pulse), _fill);
  }

  static void pickup(Canvas c, double x, double y, double t, bool health) {
    final bob = math.sin(t * 5) * 2.4;
    _fill.shader = ui.Gradient.radial(Offset(x, y + bob), 22, <Color>[
      health ? const Color(0x66FF7A6E) : const Color(0x6666A8FF),
      const Color(0x00FFFFFF),
    ]);
    c.drawCircle(Offset(x, y + bob), 22, _fill);
    _fill.shader = null;
    _fill.color = const Color(0xF2F2F6F9);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y + bob), width: 20, height: 20),
        const Radius.circular(4),
      ),
      _fill,
    );
    _fill.color = health ? const Color(0xFFE0524B) : const Color(0xFF3F7FB5);
    if (health) {
      c.drawRect(Rect.fromCenter(center: Offset(x, y + bob), width: 5, height: 13), _fill);
      c.drawRect(Rect.fromCenter(center: Offset(x, y + bob), width: 13, height: 5), _fill);
    } else {
      c.drawRect(Rect.fromCenter(center: Offset(x, y + bob - 1), width: 12, height: 7), _fill);
      c.drawRect(Rect.fromCenter(center: Offset(x, y + bob + 5), width: 6, height: 5), _fill);
    }
  }
}

// ======================================================================
// game/engine
// ======================================================================

/// Pure-Dart simulation for the game. The widget layer only reads state and
/// feeds input, so the whole game can be stepped from tests.
class GameEngine extends ChangeNotifier {
  GameEngine({int seed = 7}) : _seed = seed {
    world = CityWorld.generate(seed: seed);
    _resetState();
  }

  final int _seed;
  late CityWorld world;

  GameMode mode = GameMode.welcome;
  late Player player;
  final List<Enemy> enemies = <Enemy>[];
  final List<Bullet> bullets = <Bullet>[];
  final List<Grenade> grenades = <Grenade>[];
  final List<Particle> particles = <Particle>[];
  final List<Smoke> smoke = <Smoke>[];
  final List<Pickup> pickups = <Pickup>[];
  final List<Decal> decals = <Decal>[];
  final List<GameBanner> banners = <GameBanner>[];
  final List<Shockwave> shockwaves = <Shockwave>[];
  final List<FloatText> floaters = <FloatText>[];

  int score = 0;
  int wave = 0;
  int kills = 0;
  int spawnLeft = 0;
  double spawnTimer = 0;
  double betweenTimer = 1.4;
  double shake = 0;
  double flash = 0;
  double hint = 0;
  double time = 0;
  double camX = CityWorld.size / 2;
  double camY = CityWorld.size / 2;
  double zoom = 0.78;

  // Input.
  double stickX = 0;
  double stickY = 0;
  bool stickActive = false;
  bool firing = false;
  bool _nadeQueued = false;
  bool _reloadQueued = false;

  static const double playerSpeed = 214;
  static const double aimRange = 560;
  static const double grenadeCooldown = 7;

  void _resetState() {
    player = Player(x: world.spawn.dx, y: world.spawn.dy);
    enemies.clear();
    bullets.clear();
    grenades.clear();
    particles.clear();
    smoke.clear();
    pickups.clear();
    decals.clear();
    banners.clear();
    shockwaves.clear();
    floaters.clear();
    score = 0;
    wave = 0;
    kills = 0;
    spawnLeft = 0;
    spawnTimer = 0;
    betweenTimer = 1.4;
    shake = 0;
    flash = 0;
    hint = 0;
    time = 0;
    stickX = 0;
    stickY = 0;
    stickActive = false;
    firing = false;
    _nadeQueued = false;
    _reloadQueued = false;
    camX = player.x;
    camY = player.y;
  }

  /// Builds a fresh city and drops the player into it.
  void startGame() {
    world = CityWorld.generate(seed: _seed);
    _resetState();
    mode = GameMode.playing;
    hint = 5.5;
    banners.add(GameBanner('يلا بينا', duration: 1.6));
    notifyListeners();
  }

  void restart() => startGame();

  void pause() {
    if (mode != GameMode.playing) return;
    mode = GameMode.paused;
    stickX = 0;
    stickY = 0;
    stickActive = false;
    firing = false;
    notifyListeners();
  }

  /// Back to the basics screen (used by the pause and game-over cards).
  void showWelcome() {
    mode = GameMode.welcome;
    stickX = 0;
    stickY = 0;
    stickActive = false;
    firing = false;
    notifyListeners();
  }

  void resume() {
    if (mode != GameMode.paused) return;
    mode = GameMode.playing;
    notifyListeners();
  }

  void setStick(double x, double y, {bool active = true}) {
    stickX = x;
    stickY = y;
    stickActive = active;
    if (!active) {
      stickX = 0;
      stickY = 0;
    }
  }

  void setFiring(bool value) => firing = value;

  void requestReload() => _reloadQueued = true;

  void requestGrenade() => _nadeQueued = true;

  // ---------------------------------------------------------------- update

  void update(double dt) {
    if (mode == GameMode.paused) return;
    if (mode != GameMode.playing) {
      // Keep the world breathing on the game-over screen.
      _updateParticles(dt);
      shake = math.max(0, shake - dt * 34);
      flash = math.max(0, flash - dt * 1.6);
      _updateBanners(dt);
      notifyListeners();
      return;
    }
    time += dt;
    _updatePlayer(dt);
    _updateEnemies(dt);
    _updateBullets(dt);
    _updateGrenades(dt);
    _updateParticles(dt);
    _updatePickups(dt);
    _updateWaves(dt);
    _updateBanners(dt);

    shake = math.max(0, shake - dt * 34);
    flash = math.max(0, flash - dt * 1.6);
    hint = math.max(0, hint - dt);

    final k = 1 - math.exp(-dt * 8);
    camX += (player.x - camX) * k;
    camY += (player.y - camY) * k;
    notifyListeners();
  }

  void _updateBanners(double dt) {
    for (var i = banners.length - 1; i >= 0; i--) {
      banners[i].t -= dt;
      if (banners[i].t <= 0) banners.removeAt(i);
    }
    for (var i = floaters.length - 1; i >= 0; i--) {
      floaters[i].t += dt;
      if (floaters[i].t >= FloatText.duration) floaters.removeAt(i);
    }
    for (var i = shockwaves.length - 1; i >= 0; i--) {
      shockwaves[i].t += dt;
      if (shockwaves[i].t >= Shockwave.duration) shockwaves.removeAt(i);
    }
  }

  void _moveEntity(Movable e, double vx, double vy, double dt) {
    if (vx != 0) {
      final nx = e.x + vx * dt;
      if (!world.blocked(nx, e.y, e.r)) e.x = nx;
    }
    if (vy != 0) {
      final ny = e.y + vy * dt;
      if (!world.blocked(e.x, ny, e.r)) e.y = ny;
    }
    e.x = clampD(e.x, e.r + 2, CityWorld.size - e.r - 2);
    e.y = clampD(e.y, e.r + 2, CityWorld.size - e.r - 2);
  }

  Enemy? _nearestEnemy(double maxD) {
    Enemy? best;
    Enemy? fallback;
    var bd = maxD;
    var bfd = maxD;
    for (final e in enemies) {
      if (!e.alive) continue;
      final d = hypot2(e.x - player.x, e.y - player.y);
      if (d >= maxD) continue;
      if (d < bfd) {
        bfd = d;
        fallback = e;
      }
      if (d < bd && e.los) {
        bd = d;
        best = e;
      }
    }
    return best ?? fallback;
  }

  void _updatePlayer(double dt) {
    var mx = 0.0;
    var my = 0.0;
    if (stickActive) {
      mx = stickX;
      my = stickY;
      final len = math.sqrt(mx * mx + my * my);
      if (len > 1) {
        mx /= len;
        my /= len;
      }
    }
    final mag = math.sqrt(mx * mx + my * my);
    final px0 = player.x;
    final py0 = player.y;
    _moveEntity(player, mx * playerSpeed, my * playerSpeed, dt);
    if (dt > 0) {
      player.vx = (player.x - px0) / dt;
      player.vy = (player.y - py0) / dt;
    }
    if (mag > 0.06) player.walk += dt * 11;

    final target = _nearestEnemy(aimRange);
    final firingNow = firing;
    if (target != null && (firingNow || mag <= 0.06)) {
      final want = math.atan2(target.y - player.y, target.x - player.x);
      player.aim = lerpAngle(player.aim, want, math.min(1, dt * (firingNow ? 22 : 10)));
    } else if (mag > 0.06) {
      player.aim = lerpAngle(player.aim, math.atan2(my, mx), math.min(1, dt * 14));
    }

    player.fireCd -= dt;
    player.muzzle = math.max(0, player.muzzle - dt);
    player.hurt = math.max(0, player.hurt - dt);
    player.recoil = math.max(0, player.recoil - dt * 4);
    if (player.reloadT > 0) {
      player.reloadT -= dt;
      if (player.reloadT <= 0) player.ammo = player.mag;
    }
    if (_reloadQueued) {
      _reloadQueued = false;
      _startReload();
    }
    if (firing) {
      if (player.fireCd <= 0 && player.reloadT <= 0) {
        if (player.ammo > 0) {
          _shootPlayer();
        } else {
          _startReload();
        }
      }
    }
    player.nadeCd = math.max(0, player.nadeCd - dt);
    if (_nadeQueued) {
      _nadeQueued = false;
      _throwGrenade();
    }
  }

  void _startReload() {
    if (player.reloadT > 0 || player.ammo >= player.mag) return;
    player.reloadT = 1.0;
  }

  void _shootPlayer() {
    player.ammo--;
    player.fireCd = 0.105;
    player.muzzle = 0.055;
    player.recoil = 1;
    final a = player.aim + (math.Random().nextDouble() - 0.5) * 0.056;
    final sx = player.x + math.cos(a) * 24;
    final sy = player.y + math.sin(a) * 24;
    bullets.add(
      Bullet(
        x: sx,
        y: sy,
        vx: math.cos(a) * 1080,
        vy: math.sin(a) * 1080,
        dmg: 26,
        fromPlayer: true,
        color: const Color(0xFFFFE39A),
        width: 3.1,
        life: 1.1,
      ),
    );
    for (var i = 0; i < 3; i++) {
      final ang = a + (math.Random().nextDouble() - 0.5) * 1.2;
      final sp = 70 + math.Random().nextDouble() * 120;
      particles.add(
        Particle(
          x: sx,
          y: sy,
          vx: math.cos(ang) * sp,
          vy: math.sin(ang) * sp,
          life: 0.12,
          color: const Color(0xFFFFD36B),
          size: 2.4,
        ),
      );
    }
    smoke.add(Smoke(x: sx, y: sy, life: 0.45, size: 7));
    shake = math.max(shake, 1.8);
    if (player.ammo <= 0) _startReload();
  }

  void _throwGrenade() {
    if (player.nadeCd > 0) return;
    player.nadeCd = grenadeCooldown;
    final a = player.aim;
    grenades.add(
      Grenade(
        x: player.x + math.cos(a) * 18,
        y: player.y + math.sin(a) * 18,
        vx: math.cos(a) * 560,
        vy: math.sin(a) * 560,
      ),
    );
  }

  void _explode(double x, double y) {
    const radius = 150.0;
    for (final e in enemies) {
      if (!e.alive) continue;
      final d = hypot2(e.x - x, e.y - y);
      if (d < radius + e.r) {
        _hurtEnemy(e, 96 * (1 - d / (radius + e.r)) + 12);
      }
    }
    final pd = hypot2(player.x - x, player.y - y);
    if (pd < radius) _hurtPlayer(46 * (1 - pd / radius));
    for (var k = 0; k < 36; k++) {
      final ang = math.Random().nextDouble() * kTau;
      final sp = 60 + math.Random().nextDouble() * 380;
      particles.add(
        Particle(
          x: x,
          y: y,
          vx: math.cos(ang) * sp,
          vy: math.sin(ang) * sp,
          life: 0.25 + math.Random().nextDouble() * 0.4,
          color: math.Random().nextBool() ? const Color(0xFFFFB347) : const Color(0xFFFFE9A8),
          size: 2 + math.Random().nextDouble() * 3.4,
        ),
      );
    }
    for (var k = 0; k < 6; k++) {
      smoke.add(
        Smoke(
          x: x + (math.Random().nextDouble() - 0.5) * 40,
          y: y + (math.Random().nextDouble() - 0.5) * 40,
          life: 0.9,
          size: 16 + math.Random().nextDouble() * 18,
        ),
      );
    }
    decals.add(Decal(x: x, y: y, r: radius * 0.5, color: const Color(0x8C14100E)));
    if (decals.length > 70) decals.removeAt(0);
    shockwaves.add(Shockwave(x: x, y: y, maxRadius: radius));
    shake = math.max(shake, 13);
  }

  void _hurtEnemy(Enemy e, double dmg) {
    e.hp -= dmg;
    e.hurt = 0.14;
    for (var i = 0; i < 5; i++) {
      particles.add(
        Particle(
          x: e.x,
          y: e.y,
          vx: (math.Random().nextDouble() - 0.5) * 180,
          vy: (math.Random().nextDouble() - 0.5) * 180,
          life: 0.2 + math.Random().nextDouble() * 0.25,
          color: const Color(0xFFC0392B),
          size: 1.6 + math.Random().nextDouble() * 1.8,
        ),
      );
    }
    if (e.hp <= 0 && !e.dying) {
      e.dying = true;
      kills++;
      score += _scoreFor(e.kind);
      decals.add(
        Decal(
          x: e.x,
          y: e.y,
          r: 11 + math.Random().nextDouble() * 7,
          color: const Color(0x61701612),
        ),
      );
      if (decals.length > 70) decals.removeAt(0);
      floaters.add(
        FloatText(x: e.x, y: e.y - 16, text: '+${_scoreFor(e.kind)}', color: const Color(0xFFFFD36B)),
      );
      final roll = math.Random().nextDouble();
      if (roll < 0.22) {
        pickups.add(Pickup(x: e.x, y: e.y, kind: PickupKind.health));
      } else if (roll < 0.40) {
        pickups.add(Pickup(x: e.x, y: e.y, kind: PickupKind.ammo));
      }
    }
  }

  int _scoreFor(EnemyKind kind) => switch (kind) {
    EnemyKind.grunt => 100,
    EnemyKind.scout => 80,
    EnemyKind.heavy => 180,
    EnemyKind.sniper => 220,
  };

  void _hurtPlayer(double dmg) {
    if (mode != GameMode.playing) return;
    player.hp -= dmg;
    player.hurt = 0.2;
    shake = math.max(shake, 5.5);
    flash = math.min(0.5, flash + 0.3);
    if (player.hp <= 0) {
      player.hp = 0;
      mode = GameMode.gameOver;
      firing = false;
      stickActive = false;
      stickX = 0;
      stickY = 0;
      notifyListeners();
    }
  }

  void _updateEnemies(double dt) {
    for (var i = 0; i < enemies.length; i++) {
      final e = enemies[i];
      if (!e.alive) continue;
      e.muzzle = math.max(0, e.muzzle - dt);
      e.hurt = math.max(0, e.hurt - dt);
      final dx = player.x - e.x;
      final dy = player.y - e.y;
      final d = math.max(0.001, math.sqrt(dx * dx + dy * dy));
      final los = world.hasLineOfSight(e.x, e.y, player.x, player.y);
      e.los = los;
      e.aim = lerpAngle(e.aim, math.atan2(dy, dx), math.min(1, dt * 7));

      final range = e.preferredRange;
      var sp = 0.0;
      var mvx = 0.0;
      var mvy = 0.0;
      if (!los || d > range * 1.1) {
        sp = e.spd;
        mvx = dx / d;
        mvy = dy / d;
      } else if (d < range * 0.6) {
        sp = e.spd * 0.7;
        mvx = -dx / d;
        mvy = -dy / d;
      }
      // Strafe a little so they feel alive.
      if (sp == 0) {
        mvx = -dy / d * 0.6;
        mvy = dx / d * 0.6;
        sp = e.spd * 0.42;
      }

      for (var j = 0; j < enemies.length; j++) {
        if (j == i) continue;
        final o = enemies[j];
        final ox = e.x - o.x;
        final oy = e.y - o.y;
        final od = math.sqrt(ox * ox + oy * oy);
        if (od > 0.001 && od < 30) {
          mvx += ox / od * 0.9;
          mvy += oy / od * 0.9;
        }
      }
      final ml = math.sqrt(mvx * mvx + mvy * mvy);
      if (ml > 0.001 && sp > 0) {
        mvx /= ml;
        mvy /= ml;
        if (e.escapeT > 0) {
          e.escapeT -= dt;
          _moveEntity(e, -mvy * sp * e.escapeDir, mvx * sp * e.escapeDir, dt);
          e.walk += dt * 9;
        } else {
          final bx = e.x;
          final by = e.y;
          _moveEntity(e, mvx * sp, mvy * sp, dt);
          if ((e.x - bx).abs() < 0.06 && (e.y - by).abs() < 0.06) {
            e.stuck += dt;
            if (e.stuck > 0.22) {
              e.stuck = 0;
              e.escapeT = 0.85;
              e.escapeDir = math.Random().nextBool() ? 1 : -1;
            }
          } else {
            e.stuck = 0;
            e.walk += dt * 9;
          }
        }
      }

      e.fireCd -= dt;
      if (e.burstLeft > 0) {
        e.burstT -= dt;
        if (e.burstT <= 0) {
          _enemyShoot(e, d);
          e.burstLeft--;
          e.burstT = 0.12;
        }
      } else if (los && d < _enemyRange(e) && e.fireCd <= 0) {
        switch (e.kind) {
          case EnemyKind.heavy:
            e.burstLeft = 3;
            e.burstT = 0;
          case EnemyKind.sniper:
            _enemyShoot(e, d);
            e.fireCd = 2.6;
          case EnemyKind.grunt:
            _enemyShoot(e, d);
            e.fireCd = 1.15 + math.Random().nextDouble() * 0.9 - math.min(0.4, wave * 0.04);
          case EnemyKind.scout:
            _enemyShoot(e, d);
            e.fireCd = 0.75 + math.Random().nextDouble() * 0.6;
        }
      }
    }
    enemies.removeWhere((e) => !e.alive);
  }

  double _enemyRange(Enemy e) => switch (e.kind) {
    EnemyKind.grunt => 470,
    EnemyKind.scout => 330,
    EnemyKind.heavy => 420,
    EnemyKind.sniper => 640,
  };

  void _enemyShoot(Enemy e, double d) {
    final lead = math.min(0.5, d / 480);
    final tx = player.x + player.vx * lead * 0.85;
    final ty = player.y + player.vy * lead * 0.85;
    final aa = math.atan2(ty - e.y, tx - e.x) + (math.Random().nextDouble() - 0.5) * 0.17;
    final speed = switch (e.kind) {
      EnemyKind.sniper => 760.0,
      EnemyKind.heavy => 440.0,
      _ => 500.0,
    };
    bullets.add(
      Bullet(
        x: e.x + math.cos(aa) * 18,
        y: e.y + math.sin(aa) * 18,
        vx: math.cos(aa) * speed,
        vy: math.sin(aa) * speed,
        dmg: switch (e.kind) {
          EnemyKind.sniper => 20.0,
          EnemyKind.heavy => 11.0,
          EnemyKind.scout => 6.0,
          EnemyKind.grunt => 7.5,
        },
        fromPlayer: false,
        color: const Color(0xFFFF8C6E),
        width: e.kind == EnemyKind.sniper ? 2.6 : 2.4,
        life: 1.7,
      ),
    );
    e.muzzle = 0.06;
  }

  void _updateBullets(double dt) {
    for (var i = bullets.length - 1; i >= 0; i--) {
      final b = bullets[i];
      b.life -= dt;
      var hit = false;
      for (var s = 0; s < 2 && !hit; s++) {
        b.x += b.vx * dt / 2;
        b.y += b.vy * dt / 2;
        if (b.x < 0 || b.y < 0 || b.x > CityWorld.size || b.y > CityWorld.size) {
          hit = true;
          break;
        }
        if (world.pointBlocked(b.x, b.y)) {
          hit = true;
          for (var p = 0; p < 3; p++) {
            particles.add(
              Particle(
                x: b.x,
                y: b.y,
                vx: (math.Random().nextDouble() - 0.5) * 160,
                vy: (math.Random().nextDouble() - 0.5) * 160,
                life: 0.18,
                color: const Color(0xFFFFE6A0),
                size: 1.8,
              ),
            );
          }
          break;
        }
        if (b.fromPlayer) {
          for (final e in enemies) {
            if (!e.alive) continue;
            final dd = hypot2(e.x - b.x, e.y - b.y);
            if (dd < e.r + 6) {
              _hurtEnemy(e, b.dmg);
              hit = true;
              break;
            }
          }
        } else {
          final dd = hypot2(player.x - b.x, player.y - b.y);
          if (dd < player.r + 4) {
            _hurtPlayer(b.dmg);
            hit = true;
          }
        }
      }
      if (hit || b.life <= 0) bullets.removeAt(i);
    }
  }

  void _updateGrenades(double dt) {
    for (var i = grenades.length - 1; i >= 0; i--) {
      final n = grenades[i];
      n.fuse -= dt;
      n.spin += dt * 12;
      final nx = n.x + n.vx * dt;
      final ny = n.y + n.vy * dt;
      if (world.blocked(nx, n.y, 5)) {
        n.vx *= -0.45;
      } else {
        n.x = nx;
      }
      if (world.blocked(n.x, ny, 5)) {
        n.vy *= -0.45;
      } else {
        n.y = ny;
      }
      n.vx *= 1 - 1.4 * dt;
      n.vy *= 1 - 1.4 * dt;
      n.x = clampD(n.x, 6, CityWorld.size - 6);
      n.y = clampD(n.y, 6, CityWorld.size - 6);
      if (n.fuse <= 0) {
        _explode(n.x, n.y);
        grenades.removeAt(i);
      }
    }
  }

  void _updateParticles(double dt) {
    for (var i = particles.length - 1; i >= 0; i--) {
      final p = particles[i];
      p.life -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vx *= 1 - p.drag * dt;
      p.vy *= 1 - p.drag * dt;
      if (p.life <= 0) particles.removeAt(i);
    }
    for (var i = smoke.length - 1; i >= 0; i--) {
      final s = smoke[i];
      s.life -= dt;
      s.size += dt * 26;
      if (s.life <= 0) smoke.removeAt(i);
    }
  }

  void _updatePickups(double dt) {
    for (var i = pickups.length - 1; i >= 0; i--) {
      final p = pickups[i];
      p.t += dt;
      final d = hypot2(p.x - player.x, p.y - player.y);
      if (d < 28) {
        if (p.kind == PickupKind.health) {
          player.hp = math.min(player.maxHp, player.hp + 28);
          floaters.add(FloatText(x: p.x, y: p.y - 10, text: '+28', color: const Color(0xFF7EF0A8)));
        } else {
          player.ammo = player.mag;
          player.reloadT = 0;
          floaters.add(FloatText(x: p.x, y: p.y - 10, text: 'ذخيرة', color: const Color(0xFF8FC8FF)));
        }
        pickups.removeAt(i);
      }
    }
  }

  void _updateWaves(double dt) {
    if (spawnLeft > 0) {
      spawnTimer -= dt;
      if (spawnTimer <= 0) {
        if (enemies.length < 10) {
          _spawnEnemy();
          spawnLeft--;
          spawnTimer = math.max(0.3, 1.0 - wave * 0.05);
        } else {
          spawnTimer = 0.5;
        }
      }
    } else if (enemies.isEmpty) {
      betweenTimer -= dt;
      if (betweenTimer <= 0) {
        wave++;
        spawnLeft = 3 + wave * 2;
        spawnTimer = 0.3;
        betweenTimer = 2.4;
        if (wave > 1) score += 200;
        banners.add(GameBanner('الموجة $wave'));
      }
    }
  }

  void _spawnEnemy() {
    for (var i = 0; i < 60; i++) {
      final a = math.Random().nextDouble() * kTau;
      final d = 430 + math.Random().nextDouble() * 350;
      final x = clampD(player.x + math.cos(a) * d, 40, CityWorld.size - 40);
      final y = clampD(player.y + math.sin(a) * d, 40, CityWorld.size - 40);
      if (world.blocked(x, y, 14)) continue;
      if (!world.hasLineOfSight(player.x, player.y, x, y) && i < 30) continue;
      enemies.add(_makeEnemy(x, y));
      return;
    }
  }

  Enemy _makeEnemy(double x, double y) {
    final roll = math.Random().nextDouble();
    final kind = wave >= 4 && roll < 0.16
        ? EnemyKind.sniper
        : wave >= 3 && roll < 0.40
        ? EnemyKind.heavy
        : wave >= 2 && roll < 0.66
        ? EnemyKind.scout
        : EnemyKind.grunt;
    final baseHp = switch (kind) {
      EnemyKind.scout => 46.0,
      EnemyKind.grunt => 62.0,
      EnemyKind.heavy => 150.0,
      EnemyKind.sniper => 78.0,
    };
    final speed = switch (kind) {
      EnemyKind.scout => 148.0,
      EnemyKind.grunt => 112.0,
      EnemyKind.heavy => 88.0,
      EnemyKind.sniper => 96.0,
    };
    return Enemy(
      kind: kind,
      x: x,
      y: y,
      hp: baseHp + wave * 9,
      spd: speed + math.min(34, wave * 2.5),
    );
  }

  // ------------------------------------------------------------- test hooks

  @visibleForTesting
  void debugSpawnEnemyAt(double x, double y) => enemies.add(_makeEnemy(x, y));

  @visibleForTesting
  void debugClearEnemies() {
    enemies.clear();
    spawnLeft = 0;
  }

  @visibleForTesting
  void debugDamagePlayer(double dmg) => _hurtPlayer(dmg);

  @visibleForTesting
  void debugExplodeAt(double x, double y) => _explode(x, y);

  @visibleForTesting
  void debugSetWave(int value) => wave = value;
}

// ======================================================================
// game/effects
// ======================================================================

/// Entities and combat effects, drawn on top of the city.
class EffectsRenderer {
  static final Paint _p = Paint()..isAntiAlias = true;
  static final Paint _glow = Paint()
    ..isAntiAlias = true
    ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6);

  static void drawAll(Canvas c, GameEngine e, Rect view) {
    _decals(c, e, view);
    _props(c, e, view);
    _pickups(c, e);
    _grenades(c, e);
    _enemies(c, e);
    _player(c, e);
    _bullets(c, e, view);
    _particles(c, e);
    _shockwaves(c, e);
    _floaters(c, e);
  }

  static void _decals(Canvas c, GameEngine e, Rect view) {
    for (final d in e.decals) {
      if (!view.contains(Offset(d.x, d.y))) continue;
      _p
        ..shader = ui.Gradient.radial(Offset(d.x, d.y), d.r, <Color>[
          d.color,
          Color.fromRGBO(d.color.r.toInt(), d.color.g.toInt(), d.color.b.toInt(), 0),
        ])
        ..color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(d.x, d.y), d.r, _p);
      _p.shader = null;
    }
  }

  static void _props(Canvas c, GameEngine e, Rect view) {
    for (final p in e.world.props) {
      if (!view.overlaps(p.rect.inflate(30))) continue;
      switch (p.kind) {
        case PropKind.car:
          Sprites.car(c, p.rect, p.color, p.rot);
        case PropKind.tree:
          Sprites.tree(c, p.rect, p.color);
        case PropKind.planter:
          Sprites.planter(c, p.rect, p.color);
        case PropKind.crate:
          Sprites.crate(c, p.rect, p.color);
        case PropKind.bench:
          Sprites.bench(c, p.rect);
        case PropKind.fountain:
          Sprites.fountain(c, p.rect, p.color, e.time);
        case PropKind.lamp:
          break;
      }
    }
  }

  static void _pickups(Canvas c, GameEngine e) {
    for (final p in e.pickups) {
      Sprites.pickup(c, p.x, p.y, p.t, p.kind == PickupKind.health);
    }
  }

  static void _grenades(Canvas c, GameEngine e) {
    for (final n in e.grenades) {
      _p
        ..color = const Color(0x59000000)
        ..shader = null;
      c.drawOval(Rect.fromCenter(center: Offset(n.x + 2, n.y + 4), width: 14, height: 10), _p);
      c.save();
      c.translate(n.x, n.y);
      c.rotate(n.spin);
      _p.color = n.fuse < 0.4 ? const Color(0xFFFF6B5A) : const Color(0xFF3F4A3A);
      c.drawCircle(Offset.zero, 6.8, _p);
      _p.color = const Color(0xFF6E7A5E);
      c.drawRect(const Rect.fromLTWH(-1.5, -9, 3, 4), _p);
      c.restore();
      if (n.fuse < 0.4) {
        _glow.color = const Color(0x66FF6B5A);
        c.drawCircle(Offset(n.x, n.y), 11, _glow);
      }
    }
  }

  static void _enemies(Canvas c, GameEngine e) {
    for (final en in e.enemies) {
      if (!en.alive) continue;
      final (shirt, pants, skin) = _enemyColors(en.kind);
      if (en.kind == EnemyKind.sniper) {
        _p
          ..color = const Color(0x59FF5A4D)
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke;
        c.drawLine(
          Offset(en.x, en.y),
          Offset(en.x + math.cos(en.aim) * 420, en.y + math.sin(en.aim) * 420),
          _p,
        );
        _p.style = PaintingStyle.fill;
      }
      Sprites.character(
        c,
        x: en.x,
        y: en.y,
        ang: en.aim,
        walk: en.walk,
        shirt: shirt,
        pants: pants,
        skin: skin,
        isPlayer: false,
        muzzle: en.muzzle,
        hurt: en.hurt > 0,
        scale: en.kind == EnemyKind.heavy ? 1.34 : (en.kind == EnemyKind.scout ? 1.05 : 1.16),
      );
      if (en.hp < en.maxHp) {
        const w = 28.0;
        final ratio = (en.hp / en.maxHp).clamp(0.0, 1.0);
        final top = en.y - (en.kind == EnemyKind.heavy ? 32 : 27);
        _p.color = const Color(0x99000000);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(en.x - w / 2 - 1, top - 1, w + 2, 6),
            const Radius.circular(2),
          ),
          _p,
        );
        _p.color = const Color(0xFF3A1F1C);
        c.drawRect(Rect.fromLTWH(en.x - w / 2, top, w, 4), _p);
        _p.color = Color.lerp(const Color(0xFFE0524B), const Color(0xFFFFB37A), ratio)!;
        c.drawRect(Rect.fromLTWH(en.x - w / 2, top, w * ratio, 4), _p);
      }
    }
  }

  static (Color, Color, Color) _enemyColors(EnemyKind kind) => switch (kind) {
    EnemyKind.grunt => (const Color(0xFFA8382F), const Color(0xFF3A3F45), const Color(0xFFC98D63)),
    EnemyKind.scout => (const Color(0xFFB98B2E), const Color(0xFF3F4436), const Color(0xFFCFA07A)),
    EnemyKind.heavy => (const Color(0xFF7A2320), const Color(0xFF2B2F34), const Color(0xFFB57C55)),
    EnemyKind.sniper => (const Color(0xFF6B3F7A), const Color(0xFF33323C), const Color(0xFFC79A74)),
  };

  static void _player(Canvas c, GameEngine e) {
    final p = e.player;
    if (e.mode == GameMode.gameOver) return;
    // Aim laser.
    final laserEnd = Offset(p.x + math.cos(p.aim) * 96, p.y + math.sin(p.aim) * 96);
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = ui.Gradient.linear(Offset(p.x, p.y), laserEnd, <Color>[
        const Color(0x40FFF0AA),
        const Color(0x00FFF0AA),
      ]);
    c.drawLine(Offset(p.x, p.y), laserEnd, _p);
    _p
      ..shader = null
      ..style = PaintingStyle.fill;
    Sprites.character(
      c,
      x: p.x,
      y: p.y,
      ang: p.aim,
      walk: p.walk,
      shirt: const Color(0xFF2F6EA8),
      pants: const Color(0xFF2B3138),
      skin: const Color(0xFFD8A077),
      isPlayer: true,
      muzzle: p.muzzle,
      hurt: p.hurt > 0,
      recoil: p.recoil,
    );
  }

  static void _bullets(Canvas c, GameEngine e, Rect view) {
    for (final b in e.bullets) {
      if (!view.contains(Offset(b.x, b.y))) continue;
      final tail = Offset(b.x - b.vx * 0.017, b.y - b.vy * 0.017);
      _p
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = b.width * 3
        ..color = b.color.withValues(alpha: 0.16);
      c.drawLine(Offset(b.x, b.y), tail, _p);
      _p
        ..strokeWidth = b.width
        ..color = b.color;
      c.drawLine(Offset(b.x, b.y), tail, _p);
      _p
        ..style = PaintingStyle.fill
        ..color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(b.x, b.y), b.width * 0.42, _p);
    }
  }

  static void _particles(Canvas c, GameEngine e) {
    for (final s in e.smoke) {
      final a = (s.life / s.max).clamp(0.0, 1.0);
      _p.color = Color.fromRGBO(180, 186, 194, 0.16 * a);
      c.drawCircle(Offset(s.x, s.y), s.size, _p);
    }
    for (final p in e.particles) {
      final a = (p.life / p.max).clamp(0.0, 1.0);
      _p.color = p.color.withValues(alpha: p.color.a * a);
      c.drawRect(
        Rect.fromCenter(center: Offset(p.x, p.y), width: p.size, height: p.size),
        _p,
      );
    }
  }

  static void _shockwaves(Canvas c, GameEngine e) {
    for (final s in e.shockwaves) {
      final t = (s.t / Shockwave.duration).clamp(0.0, 1.0);
      final r = s.maxRadius * (0.25 + t * 0.95);
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * (1 - t) + 1
        ..color = Color.fromRGBO(255, 214, 140, 0.55 * (1 - t));
      c.drawCircle(Offset(s.x, s.y), r, _p);
      _p
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(Offset(s.x, s.y), r, <Color>[
          Color.fromRGBO(255, 236, 180, 0.5 * (1 - t)),
          const Color(0x00FFD36B),
        ]);
      c.drawCircle(Offset(s.x, s.y), r, _p);
      _p.shader = null;
    }
  }

  static void _floaters(Canvas c, GameEngine e) {
    for (final f in e.floaters) {
      final t = (f.t / FloatText.duration).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: f.text,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: f.color.withValues(alpha: 1 - t),
            shadows: const <Shadow>[Shadow(color: Color(0x99000000), blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(c, Offset(f.x - tp.width / 2, f.y - 26 * t));
    }
  }
}

// ======================================================================
// game/renderer
// ======================================================================

/// Draws the whole city, the entities and the screen-space overlays.
class GamePainter extends CustomPainter {
  GamePainter(this.engine) : super(repaint: engine);

  final GameEngine engine;

  static const Color _asphalt = Color(0xFF3A3E44);
  static const Color _concrete = Color(0xFF71757B);
  static const Color _lane = Color(0xFFE2CE78);

  final Paint _p = Paint()..isAntiAlias = true;
  final Paint _line = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final e = engine;
    canvas.clipRect(Offset.zero & size);
    final zoom = e.zoom;
    final halfW = size.width / (2 * zoom);
    final halfH = size.height / (2 * zoom);
    var cx = e.camX;
    var cy = e.camY;
    cx = CityWorld.size > halfW * 2 ? clampD(cx, halfW, CityWorld.size - halfW) : CityWorld.size / 2;
    cy = CityWorld.size > halfH * 2 ? clampD(cy, halfH, CityWorld.size - halfH) : CityWorld.size / 2;

    var shakeX = 0.0;
    var shakeY = 0.0;
    if (e.shake > 0.1) {
      shakeX = (math.Random().nextDouble() - 0.5) * 2 * e.shake;
      shakeY = (math.Random().nextDouble() - 0.5) * 2 * e.shake;
    }

    canvas.save();
    canvas.translate(size.width / 2 + shakeX, size.height / 2 + shakeY);
    canvas.scale(zoom);
    canvas.translate(-cx, -cy);

    final view = Rect.fromCenter(
      center: Offset(cx, cy),
      width: halfW * 2 + 140,
      height: halfH * 2 + 140,
    );
    _ground(canvas, view);
    _blocks(canvas, view);
    _roadMarkings(canvas, view);
    _buildings(canvas, view);
    EffectsRenderer.drawAll(canvas, e, view);
    canvas.restore();

    _screenOverlay(canvas, size, e);
  }

  void _ground(Canvas c, Rect view) {
    _p.shader = null;
    _p.color = _asphalt;
    c.drawRect(view, _p);
    // Faint asphalt grain.
    final rnd = math.Random(4);
    _p.color = const Color(0x0F000000);
    for (var i = 0; i < 260; i++) {
      final x = view.left + rnd.nextDouble() * view.width;
      final y = view.top + rnd.nextDouble() * view.height;
      c.drawRect(Rect.fromLTWH(x, y, 6, 6), _p);
    }
  }

  void _blocks(Canvas c, Rect view) {
    for (final b in engine.world.blocks) {
      if (!view.overlaps(b.rect.inflate(40))) continue;
      final walk = b.rect.inflate(15);
      // Sidewalk with a soft inner edge.
      _p.shader = ui.Gradient.linear(
          walk.topLeft,
          walk.bottomRight,
          const <Color>[Color(0xFF8A8E94), _concrete, Color(0xFF5C6066)],
          const <double>[0, 0.5, 1],
        );
      c.drawRRect(RRect.fromRectAndRadius(walk, const Radius.circular(7)), _p);
      _p.shader = null;
      _line
        ..color = const Color(0x40000000)
        ..strokeWidth = 1.6;
      c.drawRRect(RRect.fromRectAndRadius(walk, const Radius.circular(7)), _line);
      // Paving joints.
      _line
        ..color = const Color(0x1A000000)
        ..strokeWidth = 1;
      for (var x = walk.left + 22; x < walk.right; x += 22) {
        c.drawLine(Offset(x, walk.top + 3), Offset(x, walk.bottom - 3), _line);
      }

      switch (b.kind) {
        case BlockKind.park:
          _p.color = b.tint;
          c.drawRect(b.rect, _p);
          _p.color = const Color(0x2E000000);
          for (var i = 0; i < 5; i++) {
            final r = 18.0 + i * 9;
            c.drawCircle(
              Offset(b.rect.left + b.rect.width * (0.2 + 0.15 * i), b.rect.top + b.rect.height * 0.3 + i * 7),
              r,
              _p,
            );
          }
          _p.color = const Color(0x40D9C9A0);
          c.drawRect(Rect.fromLTWH(b.rect.left + b.rect.width * 0.45, b.rect.top, 16, b.rect.height), _p);
          c.drawRect(Rect.fromLTWH(b.rect.left, b.rect.top + b.rect.height * 0.5, b.rect.width, 16), _p);
        case BlockKind.lot:
          _p.color = const Color(0xFF33363B);
          c.drawRect(b.rect, _p);
          _p.color = const Color(0x40FFFFFF);
          for (var i = 1; i < 4; i++) {
            final y = b.rect.top + b.rect.height * i / 4;
            c.drawRect(Rect.fromLTWH(b.rect.left + 8, y - 1, b.rect.width - 16, 2), _p);
          }
        case BlockKind.plaza:
          _p.color = const Color(0xFF7E7A70);
          c.drawRect(b.rect, _p);
          _p.color = const Color(0x1F000000);
          for (var x = b.rect.left + 20; x < b.rect.right; x += 20) {
            c.drawRect(Rect.fromLTWH(x, b.rect.top, 1.4, b.rect.height), _p);
          }
          for (var y = b.rect.top + 20; y < b.rect.bottom; y += 20) {
            c.drawRect(Rect.fromLTWH(b.rect.left, y, b.rect.width, 1.4), _p);
          }
        case BlockKind.buildings:
          _p.color = const Color(0xFF4A4E54);
          c.drawRect(b.rect, _p);
      }
    }
  }

  void _roadMarkings(Canvas c, Rect view) {
    const cell = CityWorld.cell;
    const roadW = CityWorld.roadW;
    const grid = CityWorld.grid;
    // Curbs.
    _line
      ..color = const Color(0x59FFFFFF)
      ..strokeWidth = 3;
    for (var k = 0; k <= grid; k++) {
      final x = k * cell - roadW / 2;
      c.drawLine(Offset(x, view.top), Offset(x, view.bottom), _line);
      c.drawLine(Offset(x + roadW, view.top), Offset(x + roadW, view.bottom), _line);
      final y = k * cell - roadW / 2;
      c.drawLine(Offset(view.left, y), Offset(view.right, y), _line);
      c.drawLine(Offset(view.left, y + roadW), Offset(view.right, y + roadW), _line);
    }
    // Dashed centre lines.
    _line
      ..color = _lane.withValues(alpha: 0.62)
      ..strokeWidth = 3;
    const dash = 24.0;
    const gap = 20.0;
    for (var k = 0; k <= grid; k++) {
      final x = k * cell;
      for (var y = view.top - (view.top % (dash + gap)); y < view.bottom; y += dash + gap) {
        c.drawLine(Offset(x, y), Offset(x, y + dash), _line);
      }
      final yy = k * cell;
      for (var x = view.left - (view.left % (dash + gap)); x < view.right; x += dash + gap) {
        c.drawLine(Offset(x, yy), Offset(x + dash, yy), _line);
      }
    }
    // Zebra crossings around each intersection.
    _p.color = const Color(0x40FFFFFF);
    for (var i = 1; i < grid; i++) {
      for (var j = 1; j < grid; j++) {
        final ix = i * cell;
        final iy = j * cell;
        if (ix < view.left - 60 || ix > view.right + 60 || iy < view.top - 60 || iy > view.bottom + 60) {
          continue;
        }
        for (var s = 0; s < 4; s++) {
          final off = -roadW / 2 + 10 + s * 24;
          // North and south approaches (stripes run along y).
          c.drawRect(Rect.fromLTWH(ix + off, iy - roadW / 2 - 30, 12, 20), _p);
          c.drawRect(Rect.fromLTWH(ix + off, iy + roadW / 2 + 10, 12, 20), _p);
          // East and west approaches (stripes run along x).
          c.drawRect(Rect.fromLTWH(ix - roadW / 2 - 30, iy + off, 20, 12), _p);
          c.drawRect(Rect.fromLTWH(ix + roadW / 2 + 10, iy + off, 20, 12), _p);
        }
      }
    }
  }

  void _buildings(Canvas c, Rect view) {
    final rnd = math.Random(11);
    for (final b in engine.world.buildings) {
      if (!view.overlaps(b.rect.inflate(40))) continue;
      final r = b.rect;
      final wall = (r.shortestSide * 0.09).clamp(7.0, 15.0);
      // Soft cast shadow toward the lower right.
      for (var i = 4; i >= 1; i--) {
        _p.color = Color.fromRGBO(0, 0, 0, 0.028 * i);
        c.drawRRect(
          RRect.fromRectAndRadius(
            r.shift(Offset(i * 3.0, i * 3.4)).inflate(i * 1.6),
            Radius.circular(3.0 + i),
          ),
          _p,
        );
      }
      // Visible walls on the lower and right edges give the blocks height.
      _p.shader = ui.Gradient.linear(
          Offset(r.left, r.top),
          Offset(r.left, r.bottom),
          <Color>[
            Color.lerp(b.base, const Color(0xFF000000), 0.30)!,
            Color.lerp(b.base, const Color(0xFF000000), 0.52)!,
          ],
        );
      c.drawRect(Rect.fromLTRB(r.left, r.bottom - wall, r.right, r.bottom), _p);
      _p.shader = ui.Gradient.linear(
          Offset(r.left, r.top),
          Offset(r.right, r.top),
          <Color>[
            Color.lerp(b.base, const Color(0xFF000000), 0.38)!,
            Color.lerp(b.base, const Color(0xFF000000), 0.58)!,
          ],
        );
      c.drawRect(Rect.fromLTRB(r.right - wall * 0.8, r.top, r.right, r.bottom - wall), _p);
      _p.shader = null;

      // Lit windows on the visible walls.
      if (r.width > 60 && r.height > 60) {
        for (var x = r.left + 10; x < r.right - wall - 8; x += 18) {
          final lit = ((b.litSeed * 1000).toInt() + x.toInt()) % 7 == 0;
          _p.color = lit ? const Color(0xCCFFD98A) : const Color(0x6614181C);
          c.drawRect(Rect.fromLTWH(x, r.bottom - wall + wall * 0.25, 8, wall * 0.45), _p);
        }
        for (var y = r.top + 10; y < r.bottom - wall - 8; y += 18) {
          final lit = ((b.litSeed * 1000).toInt() + y.toInt()) % 9 == 0;
          _p.color = lit ? const Color(0xCCFFD98A) : const Color(0x5914181C);
          c.drawRect(Rect.fromLTWH(r.right - wall * 0.8 + wall * 0.2, y, wall * 0.4, 8), _p);
        }
      }

      // Roof.
      final roof = Rect.fromLTRB(r.left, r.top, r.right - wall * 0.8, r.bottom - wall);
      _p.shader = ui.Gradient.linear(
        roof.topLeft,
        roof.bottomRight,
        <Color>[
          Color.lerp(b.roof, const Color(0xFFFFFFFF), 0.16)!,
          b.roof,
          Color.lerp(b.roof, const Color(0xFF000000), 0.22)!,
        ],
        const <double>[0, 0.55, 1],
      );
      c.drawRect(roof, _p);
      _p.shader = null;

      // Rooftop gravel speckle.
      _p.color = const Color(0x14000000);
      for (var i = 0; i < 14; i++) {
        final s = 2.0 + rnd.nextDouble() * 4;
        c.drawRect(
          Rect.fromLTWH(
            roof.left + rnd.nextDouble() * (roof.width - s),
            roof.top + rnd.nextDouble() * (roof.height - s),
            s,
            s,
          ),
          _p,
        );
      }

      // Rooftop units with their own shadows.
      for (final u in b.units) {
        if (!roof.contains(u.center)) continue;
        _p.color = const Color(0x4D000000);
        c.drawRect(u.shift(const Offset(2.4, 2.8)), _p);
        _p.color = const Color(0xFF9AA0A6);
        c.drawRect(u, _p);
        _p.color = const Color(0xFF6E747A);
        c.drawRect(Rect.fromLTWH(u.left, u.top, u.width, u.height * 0.34), _p);
      }

      // Parapet.
      _line
        ..color = Color.lerp(b.roof, const Color(0xFFFFFFFF), 0.3)!
        ..strokeWidth = 2;
      c.drawLine(roof.topLeft, roof.topRight, _line);
      c.drawLine(roof.topLeft, roof.bottomLeft, _line);
      _line.color = const Color(0x66000000);
      c.drawLine(roof.bottomLeft, roof.bottomRight, _line);
      c.drawLine(roof.topRight, roof.bottomRight, _line);

      // Fire-escape / antenna detail on some roofs.
      if (b.style == 2 && roof.width > 70 && roof.height > 70) {
        _line
          ..color = const Color(0x8C2A2A2E)
          ..strokeWidth = 1.6;
        final cxy = roof.center;
        c.drawLine(Offset(cxy.dx, cxy.dy), Offset(cxy.dx, cxy.dy - 18), _line);
        c.drawCircle(Offset(cxy.dx, cxy.dy - 20), 3, _p..color = const Color(0xFFE0524B));
      }
    }
  }

  void _screenOverlay(Canvas c, Size size, GameEngine e) {
    // Sunlight wash from the top-left.
    _p.shader = ui.Gradient.linear(
      Offset.zero,
      Offset(size.width * 0.8, size.height),
      const <Color>[Color(0x14FFE9B0), Color(0x00000000)],
    );
    c.drawRect(Offset.zero & size, _p);
    _p.shader = null;
    // Vignette.
    _p.shader = ui.Gradient.radial(
      Offset(size.width / 2, size.height / 2),
      size.longestSide * 0.72,
      const <Color>[Color(0x00000000), Color(0x59000000)],
      const <double>[0.55, 1],
    );
    c.drawRect(Offset.zero & size, _p);
    _p.shader = null;

    if (e.flash > 0.01) {
      _p.color = Color.fromRGBO(190, 30, 20, e.flash * 0.45);
      c.drawRect(Offset.zero & size, _p);
    }

    for (final b in e.banners) {
      final fadeIn = math.min(1.0, (b.duration - b.t) / 0.25 + 0.2);
      final fadeOut = math.min(1.0, b.t / 0.5);
      final a = clampD(math.min(fadeIn, fadeOut), 0.0, 1.0);
      _text(
        c,
        b.text,
        Offset(size.width / 2, size.height * 0.26),
        40,
        const Color(0xFFFFD36B),
        a,
        weight: FontWeight.w900,
      );
    }

    if (e.hint > 0 && e.mode == GameMode.playing) {
      final a = clampD(e.hint / 1.5, 0.0, 1.0) * 0.92;
      _text(
        c,
        'حرّك بالعصا، واضغط نار لما تشوف حد',
        Offset(size.width / 2, size.height * 0.62),
        15,
        const Color(0xFFDBE6EE),
        a,
        weight: FontWeight.w700,
      );
    }
  }

  void _text(
    Canvas c,
    String text,
    Offset centre,
    double size,
    Color color,
    double alpha, {
    FontWeight weight = FontWeight.w700,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: size,
          fontWeight: weight,
          color: color.withValues(alpha: alpha),
          shadows: const <Shadow>[Shadow(color: Color(0xA6000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(c, Offset(centre.dx - tp.width / 2, centre.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => true;
}

/// The corner minimap: buildings, enemies, the player and the camera window.
class MinimapPainter extends CustomPainter {
  MinimapPainter(this.engine) : super(repaint: engine);

  final GameEngine engine;
  final Paint _p = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / CityWorld.size;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)));
    _p.color = const Color(0xE60C1014);
    canvas.drawRect(Offset.zero & size, _p);
    _p.color = const Color(0x8CB6C0CC);
    for (final b in engine.world.buildings) {
      canvas.drawRect(
        Rect.fromLTWH(b.rect.left * k, b.rect.top * k, b.rect.width * k, b.rect.height * k),
        _p,
      );
    }
    _p.color = const Color(0xFFFF5A4D);
    for (final e in engine.enemies) {
      canvas.drawRect(Rect.fromLTWH(e.x * k - 1.4, e.y * k - 1.4, 3, 3), _p);
    }
    for (final p in engine.pickups) {
      _p.color = p.kind == PickupKind.health ? const Color(0xFF7EF0A8) : const Color(0xFF8FC8FF);
      canvas.drawRect(Rect.fromLTWH(p.x * k - 1, p.y * k - 1, 2.4, 2.4), _p);
    }
    final pl = engine.player;
    _p.color = const Color(0xFF7EF0A8);
    canvas.drawCircle(Offset(pl.x * k, pl.y * k), 2.8, _p);
    _p
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(pl.x * k, pl.y * k),
      Offset(pl.x * k + math.cos(pl.aim) * 7, pl.y * k + math.sin(pl.aim) * 7),
      _p,
    );
    _p
      ..style = PaintingStyle.fill
      ..color = const Color(0x38FFFFFF);
    final halfW = size.width / (2 * engine.zoom) * k;
    final halfH = size.height / (2 * engine.zoom) * k;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(engine.camX * k, engine.camY * k), width: halfW * 2, height: halfH * 2),
      _p..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant MinimapPainter oldDelegate) => true;
}

// ======================================================================
// ui/theme
// ======================================================================

/// Palette and shared text styles for the game UI.
class HarbColors {
  static const Color bg = Color(0xFF0B0E11);
  static const Color panel = Color(0xE60F1418);
  static const Color panelSoft = Color(0xCC161C22);
  static const Color accent = Color(0xFF7EF0A8);
  static const Color accentDeep = Color(0xFF3FBF78);
  static const Color gold = Color(0xFFFFD36B);
  static const Color danger = Color(0xFFE0524B);
  static const Color text = Color(0xFFEEF3F7);
  static const Color muted = Color(0xFF9DAAB6);
  static const Color steel = Color(0xFF3F7FB5);
  static const Color brass = Color(0xFFC8A13A);
}

class HarbTheme {
  static const String fontFamily = 'Tajawal';

  static ThemeData build() {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: fontFamily);
    return base.copyWith(
      scaffoldBackgroundColor: HarbColors.bg,
      colorScheme: base.colorScheme.copyWith(
        primary: HarbColors.accent,
        secondary: HarbColors.gold,
        surface: HarbColors.panel,
        onSurface: HarbColors.text,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: HarbColors.text,
        displayColor: HarbColors.text,
      ),
    );
  }

  static const TextStyle chip = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: HarbColors.text,
    height: 1.1,
  );

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 34,
    fontWeight: FontWeight.w900,
    color: HarbColors.text,
    height: 1.1,
  );
}

// ======================================================================
// ui/hud
// ======================================================================

/// Health, score, wave, ammo, the minimap and the pause button.
class HudLayer extends StatelessWidget {
  const HudLayer({super.key, required this.engine, required this.onPause});

  final GameEngine engine;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final p = engine.player;
    final hpRatio = (p.hp / p.maxHp).clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Stack(
          children: <Widget>[
            Align(
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  HealthBar(ratio: hpRatio, hp: p.hp, maxHp: p.maxHp),
                  const SizedBox(height: 7),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      HudChip(
                        key: const Key('score-text'),
                        icon: Icons.star_rounded,
                        text: 'النقاط: ${engine.score}',
                        color: HarbColors.gold,
                      ),
                      const SizedBox(width: 7),
                      HudChip(
                        key: const Key('wave-text'),
                        icon: Icons.waves_rounded,
                        text: 'الموجة: ${math.max(1, engine.wave)}',
                        color: HarbColors.accent,
                      ),
                      const SizedBox(width: 7),
                      HudChip(
                        key: const Key('kills-text'),
                        icon: Icons.gps_fixed_rounded,
                        text: '${engine.kills}',
                        color: HarbColors.muted,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  PauseButton(onPressed: onPause),
                  const SizedBox(width: 8),
                  MinimapBox(engine: engine),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HealthBar extends StatelessWidget {
  const HealthBar({super.key, required this.ratio, required this.hp, required this.maxHp});

  final double ratio;
  final double hp;
  final double maxHp;

  @override
  Widget build(BuildContext context) {
    final low = ratio < 0.34;
    return Container(
      width: 178,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xCC0A0E12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x33FFFFFF), width: 1.4),
      ),
      child: Stack(
        alignment: AlignmentDirectional.center,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              height: 16,
              width: double.infinity,
              child: Stack(
                children: <Widget>[
                  const ColoredBox(color: Color(0xFF2A1414), child: SizedBox.expand()),
                  FractionallySizedBox(
                    widthFactor: ratio,
                    alignment: AlignmentDirectional.centerStart,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: low
                              ? const <Color>[Color(0xFFE0524B), Color(0xFFFF8A7A)]
                              : const <Color>[Color(0xFF4BE08A), Color(0xFF8EF0A8)],
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Text(
            '${hp.round()} / ${maxHp.round()}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontFamily: HarbTheme.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: Color(0xF2FFFFFF),
              shadows: <Shadow>[Shadow(color: Color(0xCC000000), blurRadius: 3)],
            ),
          ),
        ],
      ),
    );
  }
}

class HudChip extends StatelessWidget {
  const HudChip({super.key, required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xCC0A0E12),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x26FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(text, style: HarbTheme.chip),
        ],
      ),
    );
  }
}

class PauseButton extends StatelessWidget {
  const PauseButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('pause-button'),
      color: const Color(0xCC0A0E12),
      shape: const CircleBorder(side: BorderSide(color: Color(0x33FFFFFF))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.pause_rounded, size: 22, color: HarbColors.text),
        ),
      ),
    );
  }
}

class MinimapBox extends StatelessWidget {
  const MinimapBox({super.key, required this.engine, this.size = 108});

  final GameEngine engine;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x40FFFFFF), width: 1.6),
        boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66000000), blurRadius: 8)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: CustomPaint(painter: MinimapPainter(engine)),
      ),
    );
  }
}

/// Virtual stick. Reports a normalised vector while a finger is held on it.
class Joystick extends StatefulWidget {
  const Joystick({super.key, required this.onChanged, this.size = 150});

  final void Function(double x, double y, bool active) onChanged;
  final double size;

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  int? _pointer;
  Offset _knob = Offset.zero;

  double get _radius => widget.size / 2 - 26;

  void _handle(Offset local, Offset center) {
    var d = local - center;
    final len = d.distance;
    if (len > _radius) d = d * (_radius / len);
    final mag = (d.distance / _radius).clamp(0.0, 1.0);
    final nx = d.distance == 0 ? 0.0 : d.dx / d.distance;
    final ny = d.distance == 0 ? 0.0 : d.dy / d.distance;
    setState(() => _knob = d);
    widget.onChanged(nx * mag, ny * mag, true);
  }

  void _release() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0, false);
  }

  @override
  Widget build(BuildContext context) {
    final centre = Offset(widget.size / 2, widget.size / 2);
    return Listener(
      onPointerDown: (event) {
        _pointer = event.pointer;
        _handle(event.localPosition, centre);
      },
      onPointerMove: (event) {
        if (_pointer == event.pointer) _handle(event.localPosition, centre);
      },
      onPointerUp: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _release();
        }
      },
      onPointerCancel: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _release();
        }
      },
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x400A0E12),
          border: Border.all(color: const Color(0x33FFFFFF), width: 2),
          boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x4D000000), blurRadius: 12)],
        ),
        child: Stack(
          children: <Widget>[
            Center(
              child: Icon(
                Icons.control_camera_rounded,
                size: widget.size * 0.42,
                color: const Color(0x1FFFFFFF),
              ),
            ),
            Center(
              child: Transform.translate(
                offset: _knob,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: Alignment(-0.35, -0.4),
                      colors: <Color>[Color(0xB3FFFFFF), Color(0x738CAABE)],
                    ),
                    boxShadow: <BoxShadow>[BoxShadow(color: Color(0x59000000), blurRadius: 8)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The action pad: fire, grenade, reload.
class ActionPad extends StatelessWidget {
  const ActionPad({super.key, required this.engine});

  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    final p = engine.player;
    final reloading = p.reloadT > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AmmoChip(engine: engine),
                const SizedBox(height: 6),
                HoldButton(
                  key: const Key('fire-button'),
                  label: 'نار',
                  size: 104,
                  colors: const <Color>[Color(0xFFE8584C), Color(0xFFA52C25)],
                  onDown: () => engine.setFiring(true),
                  onUp: () => engine.setFiring(false),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                HoldButton(
                  key: const Key('grenade-button'),
                  label: 'قنبلة',
                  size: 68,
                  colors: const <Color>[Color(0xFFC8A13A), Color(0xFF7D6018)],
                  cooldown: engine.player.nadeCd / GameEngine.grenadeCooldown,
                  onDown: engine.requestGrenade,
                ),
                const SizedBox(height: 10),
                HoldButton(
                  key: const Key('reload-button'),
                  label: reloading ? '···' : 'تعبئة',
                  size: 68,
                  colors: const <Color>[Color(0xFF3F7FB5), Color(0xFF22496B)],
                  cooldown: reloading ? p.reloadT : 0,
                  onDown: engine.requestReload,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class AmmoChip extends StatelessWidget {
  const AmmoChip({super.key, required this.engine});

  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    final p = engine.player;
    final text = p.reloadT > 0 ? '··· / ${p.mag}' : '${p.ammo} / ${p.mag}';
    return Container(
      key: const Key('ammo-text'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xD90A0E12),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Text(
        text,
        textDirection: TextDirection.ltr,
        style: const TextStyle(
          fontFamily: HarbTheme.fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w900,
          color: HarbColors.text,
        ),
      ),
    );
  }
}

/// A round button that reports press-down and press-up, with an optional
/// cooldown arc.
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.label,
    required this.size,
    required this.colors,
    required this.onDown,
    this.onUp,
    this.cooldown = 0,
  });

  final String label;
  final double size;
  final List<Color> colors;
  final VoidCallback onDown;
  final VoidCallback? onUp;
  final double cooldown;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final cool = widget.cooldown.clamp(0.0, 1.0);
    return Listener(
      onPointerDown: (event) {
        setState(() => _down = true);
        widget.onDown();
      },
      onPointerUp: (event) {
        setState(() => _down = false);
        widget.onUp?.call();
      },
      onPointerCancel: (event) {
        setState(() => _down = false);
        widget.onUp?.call();
      },
      child: AnimatedScale(
        scale: _down ? 0.94 : 1,
        duration: const Duration(milliseconds: 70),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.45),
                    colors: <Color>[
                      Color.lerp(widget.colors[0], Colors.white, 0.22)!,
                      widget.colors[0],
                      widget.colors[1],
                    ],
                  ),
                  border: Border.all(color: const Color(0x59FFFFFF), width: 2),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x73000000), blurRadius: 14, offset: Offset(0, 5)),
                  ],
                ),
              ),
              if (cool > 0.001)
                Positioned.fill(
                  child: CustomPaint(painter: CooldownPainter(cool)),
                ),
              Text(
                widget.label,
                style: TextStyle(
                  fontFamily: HarbTheme.fontFamily,
                  fontSize: widget.size * 0.2,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFFFFF),
                  shadows: const <Shadow>[Shadow(color: Color(0x99000000), blurRadius: 4)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CooldownPainter extends CustomPainter {
  CooldownPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final centre = rect.center;
    final radius = size.width / 2 - 2;
    final paint = Paint()
      ..color = const Color(0x8C000000)
      ..style = PaintingStyle.fill;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      -math.pi / 2,
      math.pi * 2 * value,
      true,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CooldownPainter oldDelegate) => oldDelegate.value != value;
}

// ======================================================================
// ui/welcome_screen
// ======================================================================

/// First-run screen: explains the basics, then a big ابدأ button.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.engine});

  final GameEngine engine;

  static const List<(IconData, String)> basics = <(IconData, String)>[
    (Icons.gamepad_rounded, 'العصا الشمال: حرّك بيها في المدينة'),
    (Icons.my_location_rounded, 'نار: بيضرب لوحده على أقرب عدو'),
    (Icons.autorenew_rounded, 'تعبئة: بتملّي المخزن، وبتشتغل لوحدها لو خلص'),
    (Icons.local_fire_department_rounded, 'قنبلة: انفجار حواليك، بتبرد في ٧ ثواني'),
    (Icons.waves_rounded, 'الموجات: كل موجة أعداء أكتر وأقوى، اصمد'),
  ];

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(child: CustomPaint(painter: GamePainter(engine))),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xA60B0E11), Color(0xE60B0E11)],
            ),
          ),
          child: SizedBox.expand(),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final compact = c.maxHeight < 400;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      flex: 5,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            'حرب',
                            style: HarbTheme.title.copyWith(
                              fontSize: compact ? 44 : 58,
                              color: HarbColors.gold,
                              shadows: const <Shadow>[
                                Shadow(color: Color(0x99000000), blurRadius: 14, offset: Offset(0, 4)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'لعبة حرب 2D',
                            style: TextStyle(
                              fontFamily: HarbTheme.fontFamily,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: HarbColors.muted,
                            ),
                          ),
                          SizedBox(height: compact ? 14 : 22),
                          _StartButton(onPressed: engine.startGame),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: HarbColors.panel,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0x26FFFFFF)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'الأساسيات',
                              style: TextStyle(
                                fontFamily: HarbTheme.fontFamily,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: HarbColors.text,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final (icon, text) in basics)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0x1FFFFFFF),
                                      ),
                                      child: Icon(icon, size: 14, color: HarbColors.accent),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        text,
                                        style: const TextStyle(
                                          fontFamily: HarbTheme.fontFamily,
                                          fontSize: 13.5,
                                          height: 1.35,
                                          fontWeight: FontWeight.w500,
                                          color: HarbColors.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _StartButton extends StatefulWidget {
  const _StartButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_StartButton> createState() => _StartButtonState();
}

class _StartButtonState extends State<_StartButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 80),
          child: Container(
            key: const Key('start-button'),
            padding: const EdgeInsets.symmetric(horizontal: 54, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xFF8CF2B4), HarbColors.accentDeep],
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(color: Color(0x663FBF78), blurRadius: 20, offset: Offset(0, 8)),
              ],
            ),
            child: const Text(
              'ابدأ',
              style: TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: Color(0xFF08150F),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// ui/game_screen
// ======================================================================

/// The playable screen: canvas, HUD, stick, action pad and the overlays.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.engine});

  final GameEngine engine;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000.0;
    _last = elapsed;
    if (dt <= 0) return;
    widget.engine.update(dt.clamp(0.0, 0.05));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = widget.engine;
    return AnimatedBuilder(
      animation: engine,
      builder: (BuildContext context, Widget? child) {
        final over = engine.mode == GameMode.gameOver;
        final paused = engine.mode == GameMode.paused;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const ColoredBox(color: HarbColors.bg),
            RepaintBoundary(child: CustomPaint(painter: GamePainter(engine))),
            HudLayer(engine: engine, onPause: engine.pause),
            Positioned(
              left: 18,
              bottom: 18,
              child: Joystick(
                key: const Key('joystick'),
                onChanged: (double x, double y, bool active) =>
                    engine.setStick(x, y, active: active),
              ),
            ),
            Positioned(
              right: 18,
              bottom: 18,
              child: ActionPad(engine: engine),
            ),
            if (paused) _PauseOverlay(engine: engine),
            if (over) _GameOverOverlay(engine: engine),
          ],
        );
      },
    );
  }
}

class _OverlayScrim extends StatelessWidget {
  const _OverlayScrim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xCC06090C),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      decoration: BoxDecoration(
        color: const Color(0xF2111619),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x2EFFFFFF)),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x8C000000), blurRadius: 26, offset: Offset(0, 10)),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[child]),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: primary ? null : const Color(0x1FFFFFFF),
          gradient: primary
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0xFF8CF2B4), HarbColors.accentDeep],
                )
              : null,
          border: primary ? null : Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: HarbTheme.fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: primary ? const Color(0xFF08150F) : HarbColors.text,
          ),
        ),
      ),
    );
  }
}

class _GameOverOverlay extends StatelessWidget {
  const _GameOverOverlay({required this.engine});

  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    return _OverlayScrim(
      child: _Card(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'انتهت اللعبة',
              style: TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: HarbColors.danger,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'وصلت للموجة ${engine.wave} وقتلت ${engine.kills} من الأعداء.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 14,
                height: 1.5,
                color: HarbColors.muted,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'النقاط: ${engine.score}',
              style: const TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: HarbColors.gold,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _PillButton(
                  key: const Key('restart-button'),
                  label: 'العب تاني',
                  primary: true,
                  onPressed: engine.restart,
                ),
                const SizedBox(width: 10),
                _PillButton(
                  label: 'الأساسيات',
                  onPressed: engine.showWelcome,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  const _PauseOverlay({required this.engine});

  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    return _OverlayScrim(
      child: _Card(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'واقف شوية',
              style: TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: HarbColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'النقاط: ${engine.score}   •   الموجة: ${engine.wave}',
              style: const TextStyle(
                fontFamily: HarbTheme.fontFamily,
                fontSize: 13,
                color: HarbColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _PillButton(
                  key: const Key('resume-button'),
                  label: 'استكمال',
                  primary: true,
                  onPressed: engine.resume,
                ),
                const SizedBox(width: 10),
                _PillButton(label: 'من الأول', onPressed: engine.restart),
                const SizedBox(width: 10),
                _PillButton(label: 'الأساسيات', onPressed: engine.showWelcome),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// main
// ======================================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const HarbApp());
}

/// Root widget: shows the welcome screen first, then the game.
class HarbApp extends StatefulWidget {
  const HarbApp({super.key, this.engine});

  final GameEngine? engine;

  @override
  State<HarbApp> createState() => _HarbAppState();
}

class _HarbAppState extends State<HarbApp> {
  late final GameEngine _engine = widget.engine ?? GameEngine();

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'حرب',
      debugShowCheckedModeBanner: false,
      theme: HarbTheme.build(),
      builder: (BuildContext context, Widget? child) {
        // Material supplies the default text style; without it Flutter falls
        // back to its underlined debug text style.
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Material(color: HarbColors.bg, child: child ?? const SizedBox.shrink()),
        );
      },
      home: AnimatedBuilder(
        animation: _engine,
        builder: (BuildContext context, Widget? child) {
          if (_engine.mode == GameMode.welcome) {
            return WelcomeScreen(engine: _engine);
          }
          return GameScreen(engine: _engine);
        },
      ),
    );
  }
}