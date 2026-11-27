import 'dart:math';

/// 3차원 벡터. 3D 주사위 렌더링에 필요한 최소한의 연산만 가진다.
class V3 {
  const V3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  V3 operator -() => V3(-x, -y, -z);

  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => sqrt(dot(this));

  V3 normalized() {
    final l = length;
    return V3(x / l, y / l, z / l);
  }
}

/// 3x3 회전 행렬 (행 우선).
class Rot3 {
  const Rot3._(this._m);

  /// 세 행벡터로 만든 행렬. 점 p 는 (a·p, b·p, c·p) 로 변환된다.
  factory Rot3.rows(V3 a, V3 b, V3 c) =>
      Rot3._([a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z]);

  /// [axis] 축을 기준으로 [angle] 라디안 회전 (로드리게스 공식)
  factory Rot3.axisAngle(V3 axis, double angle) {
    final k = axis.normalized();
    final c = cos(angle);
    final s = sin(angle);
    final t = 1 - c;
    return Rot3._([
      t * k.x * k.x + c,
      t * k.x * k.y - s * k.z,
      t * k.x * k.z + s * k.y,
      t * k.x * k.y + s * k.z,
      t * k.y * k.y + c,
      t * k.y * k.z - s * k.x,
      t * k.x * k.z - s * k.y,
      t * k.y * k.z + s * k.x,
      t * k.z * k.z + c,
    ]);
  }

  static const identity = Rot3._([1, 0, 0, 0, 1, 0, 0, 0, 1]);

  final List<double> _m;

  V3 apply(V3 v) => V3(
    _m[0] * v.x + _m[1] * v.y + _m[2] * v.z,
    _m[3] * v.x + _m[4] * v.y + _m[5] * v.z,
    _m[6] * v.x + _m[7] * v.y + _m[8] * v.z,
  );

  /// `this * other` : other 를 먼저 적용한 뒤 this 를 적용한다.
  Rot3 operator *(Rot3 other) {
    final out = List<double>.filled(9, 0);
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        var sum = 0.0;
        for (var k = 0; k < 3; k++) {
          sum += _m[i * 3 + k] * other._m[k * 3 + j];
        }
        out[i * 3 + j] = sum;
      }
    }
    return Rot3._(out);
  }
}

/// 정20면체의 한 면(정삼각형).
class D20Face {
  const D20Face({
    required this.indices,
    required this.normal,
    required this.center,
    required this.up,
    required this.right,
    required this.number,
  });

  /// 꼭짓점 번호 3개 (바깥에서 봤을 때 반시계 방향)
  final List<int> indices;

  /// 바깥쪽을 향한 단위 법선
  final V3 normal;
  final V3 center;

  /// 면 위에서 "위쪽"(첫 꼭짓점 방향)과 "오른쪽" 단위벡터. 숫자의 방향을 정한다.
  final V3 up;
  final V3 right;

  /// 이 면에 적힌 눈 (1~20)
  final int number;
}

/// 정20면체 모델: 꼭짓점 12개, 면 20개, 그리고 면마다 적힌 숫자.
///
/// 실제 주사위처럼 마주 보는 두 면의 합이 21 이 되도록 숫자를 배치한다.
class D20Geometry {
  D20Geometry._(this.vertices, this.faces);

  static final D20Geometry instance = _build();

  static const faceCount = 20;

  /// 외접구 반지름 1 로 정규화된 꼭짓점
  final List<V3> vertices;
  final List<D20Face> faces;

  D20Face faceFor(int number) => faces.firstWhere((f) => f.number == number);

  /// [number] 면이 화면 정면(+z)을 향하고 숫자가 똑바로 읽히는 회전.
  Rot3 orientationFacing(int number) {
    final f = faceFor(number);
    return Rot3.rows(f.right, f.up, f.normal);
  }

  /// 월드 좌표(y 가 위, 바닥은 xz 평면)에서 [number] 면이 위를 향해 놓인 회전.
  ///
  /// 정20면체는 마주 보는 면이 평행하므로, 반대편 면(21-number)이 바닥에 닿아
  /// 안정적으로 눕는다. 위에서 내려다보면 숫자가 똑바로 읽히도록 면의 "위쪽"을 -z 로 맞춘다.
  Rot3 restingOrientation(int number) {
    final f = faceFor(number);
    return Rot3.rows(f.right, f.normal, -f.up);
  }

  /// [rotation] 으로 놓인 주사위가 바닥(y=0)에 닿으려면 중심이 있어야 하는 높이 (반지름 = 1 단위).
  ///
  /// 가장 낮은 꼭짓점이 정확히 바닥에 닿도록 계산한다. 한 면으로 눕히면 내접구 반지름(≈0.795),
  /// 꼭짓점으로 서면 1.0 이 된다.
  double heightAboveFloor(Rot3 rotation) {
    var minY = double.infinity;
    for (final v in vertices) {
      minY = min(minY, rotation.apply(v).y);
    }
    return -minY;
  }

  static D20Geometry _build() {
    final phi = (1 + sqrt(5)) / 2;
    final vertices = <V3>[
      V3(-1, phi, 0),
      V3(1, phi, 0),
      V3(-1, -phi, 0),
      V3(1, -phi, 0),
      V3(0, -1, phi),
      V3(0, 1, phi),
      V3(0, -1, -phi),
      V3(0, 1, -phi),
      V3(phi, 0, -1),
      V3(phi, 0, 1),
      V3(-phi, 0, -1),
      V3(-phi, 0, 1),
    ].map((v) => v.normalized()).toList();

    const triangles = <List<int>>[
      [0, 11, 5],
      [0, 5, 1],
      [0, 1, 7],
      [0, 7, 10],
      [0, 10, 11],
      [1, 5, 9],
      [5, 11, 4],
      [11, 10, 2],
      [10, 7, 6],
      [7, 1, 8],
      [3, 9, 4],
      [3, 4, 2],
      [3, 2, 6],
      [3, 6, 8],
      [3, 8, 9],
      [4, 9, 5],
      [2, 4, 11],
      [6, 2, 10],
      [8, 6, 7],
      [9, 8, 1],
    ];

    // 법선이 바깥을 향하도록 꼭짓점 순서를 바로잡는다.
    final ordered = <List<int>>[];
    final centers = <V3>[];
    final normals = <V3>[];
    for (final t in triangles) {
      var idx = [...t];
      final a = vertices[idx[0]];
      final b = vertices[idx[1]];
      final c = vertices[idx[2]];
      final center = (a + b + c) * (1 / 3);
      var n = (b - a).cross(c - a);
      if (n.dot(center) < 0) {
        idx = [idx[0], idx[2], idx[1]];
        n = -n;
      }
      ordered.add(idx);
      centers.add(center);
      normals.add(n.normalized());
    }

    // 마주 보는 면끼리 (k, 21-k) 로 번호를 붙인다.
    final numbers = List<int>.filled(faceCount, 0);
    var next = 1;
    for (var i = 0; i < faceCount; i++) {
      if (numbers[i] != 0) continue;
      var opposite = -1;
      var best = double.infinity;
      for (var j = 0; j < faceCount; j++) {
        if (j == i || numbers[j] != 0) continue;
        final d = normals[i].dot(normals[j]); // 마주 보면 -1 에 가장 가깝다
        if (d < best) {
          best = d;
          opposite = j;
        }
      }
      numbers[i] = next;
      numbers[opposite] = faceCount + 1 - next;
      next++;
    }

    final faces = <D20Face>[];
    for (var i = 0; i < faceCount; i++) {
      final n = normals[i];
      final v0 = vertices[ordered[i][0]];
      final up = (v0 - n * v0.dot(n)).normalized();
      faces.add(
        D20Face(
          indices: ordered[i],
          normal: n,
          center: centers[i],
          up: up,
          right: up.cross(n),
          number: numbers[i],
        ),
      );
    }
    return D20Geometry._(vertices, faces);
  }
}
