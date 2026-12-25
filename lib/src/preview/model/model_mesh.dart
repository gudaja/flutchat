import 'dart:math' as math;
import 'dart:typed_data';

/// Jednostka długości zapisana w pliku (tylko 3MF ją podaje).
enum ModelUnit { micron, millimeter, centimeter, meter, inch, foot }

/// Która oś pliku wskazuje górę: STL i 3MF (druk 3D, CAD) mają Z, OBJ i PLY zwykle Y.
enum ModelUpAxis { z, y }

/// Dlaczego modelu nie da się pokazać.
enum ModelProblem {
  /// Plik uszkodzony albo w innym formacie.
  corrupted,

  /// Plik bez ani jednego trójkąta do pokazania.
  empty,

  /// Więcej trójkątów niż limit podglądu ([ModelReadException.limit]).
  tooManyTriangles,

  /// Archiwum 3MF rozpakowane przekroczyłoby limit ([ModelReadException.size]).
  tooLargeUnpacked,

  /// Składowe 3MF odwołują się same do siebie.
  componentCycle,

  /// Model za złożony dla podglądu (STEP: liczba encji albo wystąpień części;
  /// [ModelReadException.limit]).
  tooComplex,

  /// STEP bez brył i powierzchni (np. sam rysunek 2D albo krzywe).
  noSolids,

  /// STEP z bryłami, z których żadnej ściany podgląd nie umie pokazać.
  unsupportedGeometry,
}

final class ModelReadException implements Exception {
  const ModelReadException(this.problem, {this.limit, this.size});

  final ModelProblem problem;
  final int? limit;
  final int? size;

  @override
  String toString() => 'ModelReadException($problem)';
}

/// Limity czytania: trójkątów, rozpakowanych części 3MF i liczenia brył STEP.
final class ModelLimits {
  const ModelLimits({
    required this.maxTriangles,
    required this.maxUnpacked,
    this.step = const StepLimits(),
  });

  final int maxTriangles;

  /// Suma rozpakowanych części archiwum 3MF, które czytamy.
  final int maxUnpacked;
  final StepLimits step;
}

/// Limity czytania STEP: liczba encji (pamięć indeksu i struktury), czas dzielenia brył
/// (potem zostaje to, co policzone) i punkty zagęszczania (pamięć siatki).
final class StepLimits {
  const StepLimits({
    this.maxEntities = 4000000,
    this.time = const Duration(seconds: 20),
    this.maxRefinePoints = 1 << 22,
  });

  final int maxEntities;
  final Duration time;
  final int maxRefinePoints;
}

/// Siatka trójkątów: współrzędne wierzchołków (x, y, z) i po trzy indeksy na trójkąt.
/// [faceColors] (0xAARRGGBB, 0: kolor z motywu) tylko wtedy, gdy plik podaje kolory.
final class ModelMesh {
  ModelMesh({required this.positions, required this.indices, this.faceColors});

  final Float32List positions;
  final Uint32List indices;
  final Uint32List? faceColors;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;

  /// Najmniejsze i największe współrzędne: [minX, minY, minZ, maxX, maxY, maxZ].
  Float64List bounds() {
    final b = Float64List.fromList([
      double.infinity,
      double.infinity,
      double.infinity,
      double.negativeInfinity,
      double.negativeInfinity,
      double.negativeInfinity,
    ]);
    final p = positions;
    // Tylko wierzchołki trójkątów: plik może mieć wierzchołki bez ścian.
    final used = Uint8List(vertexCount);
    for (final i in indices) {
      used[i] = 1;
    }
    for (var v = 0; v < used.length; v++) {
      if (used[v] == 0) continue;
      for (var k = 0; k < 3; k++) {
        final value = p[v * 3 + k];
        if (value < b[k]) b[k] = value;
        if (value > b[k + 3]) b[k + 3] = value;
      }
    }
    return b;
  }
}

/// Wynik czytania: siatka i to, co użytkownik powinien o niej wiedzieć.
final class ModelReadResult {
  const ModelReadResult({
    required this.mesh,
    this.unit,
    this.upAxis = ModelUpAxis.z,
    this.skipped = 0,
    this.truncated = false,
    this.edges,
    this.faces = 0,
    this.skippedFaces = 0,
    this.interrupted = false,
    this.limited = false,
  });

  final ModelMesh mesh;

  /// Jednostka z pliku; null: plik jej nie podaje.
  final ModelUnit? unit;
  final ModelUpAxis upAxis;

  /// Pominięte trójkąty: współrzędne NaN albo nieskończone, zerowe pole, złe indeksy.
  final int skipped;

  /// Plik kończy się wcześniej, niż zapowiada nagłówek.
  final bool truncated;

  /// Krawędzie do narysowania (pary indeksów wierzchołków [mesh]); null: liczone z siatki.
  final Uint32List? edges;

  /// Bryły (STEP): ściany wszystkie i pominięte (nieobsługiwane albo nieudane).
  final int faces;
  final int skippedFaces;

  /// Liczenie przerwane po limicie czasu albo trójkątów: widać część modelu.
  final bool interrupted;
  final bool limited;
}

/// Składa siatkę z wierzchołków i trójkątów dowolnego formatu. Tablice rosną w miarę
/// potrzeby (nigdy z liczby podanej w nagłówku pliku). Wierzchołki o tych samych
/// współrzędnych łączy w jeden (STL zapisuje każdy trójkąt osobno; krawędzie i pamięć
/// potrzebują wspólnych). Trójkąt z NaN, nieskończonością, zerowym polem albo złym
/// indeksem jest pomijany i liczony w [skipped].
final class MeshBuilder {
  MeshBuilder({required this.maxTriangles});

  final int maxTriangles;

  Float32List _positions = Float32List(3 * 256);
  int _vertexCount = 0;
  Uint32List _indices = Uint32List(3 * 256);
  int _triangleCount = 0;
  Uint32List? _colors;

  /// Tablica mieszająca: indeks wierzchołka + 1 (0: puste miejsce).
  Int32List _table = Int32List(1024);

  int skipped = 0;
  bool truncated = false;

  /// Czytnik przestał dodawać trójkąty, bo kolejna część przekroczyłaby [maxTriangles]
  /// (STEP pokazuje wtedy część modelu z uwagą).
  bool limitReached = false;

  int get vertexCount => _vertexCount;
  int get triangleCount => _triangleCount;

  /// Rezerwa pamięci na [triangles] trójkątów, gdy liczbę ogranicza już rozmiar pliku
  /// w pamięci (np. binarny STL po sprawdzeniu długości). Nie dla liczb z nagłówka.
  void reserveTriangles(int triangles) {
    final wanted = math.min(triangles, maxTriangles) * 3;
    if (wanted > _indices.length) _indices = _grown(_indices, wanted);
  }

  /// Wierzchołek; zwraca jego indeks (ten sam dla tych samych współrzędnych).
  /// Współrzędne nie są tu sprawdzane, robi to [addTriangle].
  int addVertex(double x, double y, double z) {
    if (_vertexCount * 3 + 3 > _positions.length) {
      _positions = _grown(_positions, _vertexCount * 3 + 3);
    }
    final p = _positions;
    final at = _vertexCount * 3;
    // -0.0 i 0.0 to ten sam punkt.
    p[at] = x == 0 ? 0 : x;
    p[at + 1] = y == 0 ? 0 : y;
    p[at + 2] = z == 0 ? 0 : z;
    final bits = p.buffer.asUint32List(p.offsetInBytes, p.length);
    final bx = bits[at], by = bits[at + 1], bz = bits[at + 2];
    final mask = _table.length - 1;
    var slot = _hash(bx, by, bz) & mask;
    while (true) {
      final entry = _table[slot];
      if (entry == 0) break;
      final o = (entry - 1) * 3;
      if (bits[o] == bx && bits[o + 1] == by && bits[o + 2] == bz) {
        return entry - 1;
      }
      slot = (slot + 1) & mask;
    }
    _table[slot] = _vertexCount + 1;
    _vertexCount++;
    if (_vertexCount * 2 > _table.length) _rehash();
    return _vertexCount - 1;
  }

  /// Trójkąt z indeksów [addVertex]; [color] 0xAARRGGBB albo 0 (kolor z motywu).
  void addTriangle(int a, int b, int c, [int color = 0]) {
    final n = _vertexCount;
    if (a < 0 || b < 0 || c < 0 || a >= n || b >= n || c >= n) {
      skipped++;
      return;
    }
    if (a == b || b == c || a == c) {
      skipped++;
      return;
    }
    final p = _positions;
    final ax = p[a * 3], ay = p[a * 3 + 1], az = p[a * 3 + 2];
    final bx = p[b * 3] - ax, by = p[b * 3 + 1] - ay, bz = p[b * 3 + 2] - az;
    final cx = p[c * 3] - ax, cy = p[c * 3 + 1] - ay, cz = p[c * 3 + 2] - az;
    final nx = by * cz - bz * cy;
    final ny = bz * cx - bx * cz;
    final nz = bx * cy - by * cx;
    final area = nx * nx + ny * ny + nz * nz;
    // NaN i nieskończoność dają tu NaN albo nieskończoność; zero to zerowe pole.
    if (!(area > 0) || area == double.infinity || !ax.isFinite) {
      skipped++;
      return;
    }
    if (_triangleCount >= maxTriangles) {
      throw ModelReadException(
        ModelProblem.tooManyTriangles,
        limit: maxTriangles,
      );
    }
    if (_triangleCount * 3 + 3 > _indices.length) {
      _indices = _grown(_indices, _triangleCount * 3 + 3);
    }
    final at = _triangleCount * 3;
    _indices[at] = a;
    _indices[at + 1] = b;
    _indices[at + 2] = c;
    if (color != 0 || _colors != null) {
      var colors = _colors ??= Uint32List(_indices.length ~/ 3);
      if (_triangleCount >= colors.length) {
        colors = _colors = _grown(colors, _indices.length ~/ 3);
      }
      colors[_triangleCount] = color;
    }
    _triangleCount++;
  }

  /// Trójkąt z samych współrzędnych (STL, składowe 3MF).
  void addTriangleXyz(
    double x0,
    double y0,
    double z0,
    double x1,
    double y1,
    double z1,
    double x2,
    double y2,
    double z2, [
    int color = 0,
  ]) {
    if (!(x0.isFinite &&
        y0.isFinite &&
        z0.isFinite &&
        x1.isFinite &&
        y1.isFinite &&
        z1.isFinite &&
        x2.isFinite &&
        y2.isFinite &&
        z2.isFinite)) {
      skipped++;
      return;
    }
    addTriangle(
      addVertex(x0, y0, z0),
      addVertex(x1, y1, z1),
      addVertex(x2, y2, z2),
      color,
    );
  }

  /// Czy wierzchołek [v] ma skończone współrzędne.
  bool isFiniteVertex(int v) {
    final p = _positions;
    return v >= 0 &&
        v < _vertexCount &&
        p[v * 3].isFinite &&
        p[v * 3 + 1].isFinite &&
        p[v * 3 + 2].isFinite;
  }

  /// Współrzędna [axis] wierzchołka [v].
  double coordinate(int v, int axis) => _positions[v * 3 + axis];

  ModelMesh build() {
    final colors = _colors;
    return ModelMesh(
      positions: Float32List.fromList(
        Float32List.sublistView(_positions, 0, _vertexCount * 3),
      ),
      indices: Uint32List.fromList(
        Uint32List.sublistView(_indices, 0, _triangleCount * 3),
      ),
      faceColors: colors == null
          ? null
          : Uint32List.fromList(
              Uint32List.sublistView(colors, 0, _triangleCount),
            ),
    );
  }

  void _rehash() {
    final table = Int32List(_table.length * 2);
    final mask = table.length - 1;
    final p = _positions;
    final bits = p.buffer.asUint32List(p.offsetInBytes, p.length);
    for (var v = 0; v < _vertexCount; v++) {
      final o = v * 3;
      var slot = _hash(bits[o], bits[o + 1], bits[o + 2]) & mask;
      while (table[slot] != 0) {
        slot = (slot + 1) & mask;
      }
      table[slot] = v + 1;
    }
    _table = table;
  }
}

int _hash(int x, int y, int z) {
  // Mieszanie w 30 bitach: liczby całkowite na web to liczby zmiennoprzecinkowe.
  var h = (x ^ (x >> 15)) & 0x3fffffff;
  h = (h * 0x2f6b + (y ^ (y >> 13))) & 0x3fffffff;
  h = (h * 0x2f6b + (z ^ (z >> 11))) & 0x3fffffff;
  return (h ^ (h >> 16)) & 0x3fffffff;
}

/// Kopia [list] o pojemności co najmniej [minLength] (podwajanie).
T _grown<T extends TypedData>(T list, int minLength) {
  final length = list.lengthInBytes ~/ list.elementSizeInBytes;
  var capacity = math.max(length * 2, 256);
  while (capacity < minLength) {
    capacity *= 2;
  }
  return switch (list) {
    final Float32List l => (Float32List(capacity)..setAll(0, l)) as T,
    final Uint32List l => (Uint32List(capacity)..setAll(0, l)) as T,
    final Int32List l => (Int32List(capacity)..setAll(0, l)) as T,
    _ => throw ArgumentError.value(list),
  };
}

/// Rosnąca tablica liczb całkowitych bez znaku (np. odwzorowanie wierzchołków pliku).
final class GrowableUint32 {
  Uint32List _data = Uint32List(256);
  int length = 0;

  void add(int value) {
    if (length == _data.length) _data = _grown(_data, length + 1);
    _data[length++] = value;
  }

  int operator [](int i) => _data[i];

  /// Kopia o dokładnej długości.
  Uint32List toList() =>
      Uint32List.fromList(Uint32List.sublistView(_data, 0, length));
}
