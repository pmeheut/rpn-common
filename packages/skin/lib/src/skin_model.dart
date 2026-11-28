import 'geometry.dart';
import 'screen.dart';

/// A problem in a skin file, with the JSON path where it was found.
class SkinFormatException implements Exception {
  SkinFormatException(this.path, this.message);
  final String path;
  final String message;
  @override
  String toString() => 'Skin error at $path: $message';
}

/// A whole skin: theme, keyboards and the variants chosen by screen rules.
///
/// The skin file format is described in the apps' documentation.
/// The top-level fields of a skin file, as [Skin.fromJson] reads them.
/// Anything else is read by nothing.
const skinFileFields = {
  'formatVersion',
  'id',
  'name',
  'models',
  'colors',
  'keyStyles',
  'keys',
  'keyboards',
  'switches',
  'shortcuts',
  'variants',
  'modelKeys',
};

class Skin {
  Skin({
    required this.id,
    required this.name,
    required this.models,
    required this.colors,
    required this.keyStyles,
    required this.keys,
    required this.keyboards,
    required this.variants,
    this.modelKeys = const {},
    this.switches = const {},
    this.shortcuts = const {},
  });

  static const formatVersion = 1;

  final String id;
  final String name;
  final List<String> models;

  /// Colour tokens, as 0xAARRGGBB.
  final Map<String, int> colors;
  final Map<String, KeyStyle> keyStyles;

  /// Per-key settings (style, label override, action), by key id.
  final Map<String, KeySettings> keys;

  /// Per-model replacements of [keys], for a skin that serves several
  /// models (on the HP-10C, key 43 is P/R, not the blue g key).
  final Map<String, Map<String, KeySettings>> modelKeys;
  final Map<String, KeyboardDef> keyboards;

  /// Tried in order; the first whose conditions match the screen is used.
  final List<Variant> variants;

  /// Slide switches (PRGM–RUN, DEG–RAD…), by id; a `switch` layout node
  /// places them.
  final Map<String, SwitchDef> switches;

  /// The computer-keyboard shortcuts this skin changes: function (a legend,
  /// as the shortcuts package names it) → its chords, written as
  /// `[ctrl+][alt+][shift+]key` (`q`, `\\`, `alt+Enter`, `Page Down`). A
  /// function listed here has exactly these chords (an empty list: none);
  /// the others keep the family's defaults. The app reads it with the
  /// shortcuts package.
  final Map<String, List<String>> shortcuts;

  /// The first of [ids] that [model] has (null: that model has none).
  SwitchDef? switchFor(List<String> ids, String model) {
    for (final id in ids) {
      final d = switches[id];
      if (d != null && d.isFor(model)) return d;
    }
    return null;
  }

  int color(String token, [int fallback = 0xFFFF00FF]) =>
      colors[token] ?? fallback;

  KeyStyle styleOf(String keyId) {
    final k = keys[keyId];
    final st =
        keyStyles[k?.style ?? 'default'] ??
        keyStyles['default'] ??
        const KeyStyle();
    return k == null ? st : st._withKey(k);
  }

  factory Skin.fromJson(Map<String, Object?> j) {
    final r = _Reader(j, r'$');
    final v = r.integer('formatVersion');
    if (v != formatVersion) {
      throw SkinFormatException(
        r'$.formatVersion',
        'expected $formatVersion, found $v',
      );
    }
    final colors = <String, int>{};
    r
        .object('colors', optional: true)
        ?.forEachEntry((k, c) => colors[k] = c.color());
    final styles = <String, KeyStyle>{};
    r
        .object('keyStyles', optional: true)
        ?.forEachEntry((k, s) => styles[k] = KeyStyle._read(s, colors));
    final keys = <String, KeySettings>{};
    r
        .object('keys', optional: true)
        ?.forEachEntry((k, s) => keys[k] = KeySettings._read(s, colors));
    final keyboards = <String, KeyboardDef>{};
    r
        .object('keyboards')!
        .forEachEntry((k, s) => keyboards[k] = KeyboardDef._read(s));
    final switches = <String, SwitchDef>{};
    r
        .object('switches', optional: true)
        ?.forEachEntry((k, s) => switches[k] = SwitchDef._read(k, s, colors));
    final shortcuts = <String, List<String>>{};
    final sc = r.object('shortcuts', optional: true);
    sc?.forEachEntry((fn, _) {
      shortcuts[fn] = [
        for (final c in sc.list(fn))
          if (c.asString() case final s when s.isNotEmpty)
            s
          else
            throw SkinFormatException(c.path, 'empty chord'),
      ];
    });
    final variants = [
      for (final x in r.list('variants')) Variant._read(x, keyboards),
    ];
    if (variants.isEmpty) {
      throw SkinFormatException(
        r'$.variants',
        'at least one variant is needed',
      );
    }
    void check(LayoutNode n, String variant) {
      if (n is BoxNode) {
        for (final c in n.children) {
          check(c.node, variant);
        }
      }
      if (n is SwitchNode) {
        for (final id in n.ids) {
          if (!switches.containsKey(id)) {
            throw SkinFormatException(
              '\$.variants[$variant]',
              'unknown switch "$id"',
            );
          }
        }
      }
    }

    for (final v in variants) {
      check(v.root, v.id);
    }
    final modelKeys = <String, Map<String, KeySettings>>{};
    r.object('modelKeys', optional: true)?.forEachEntry((model, m) {
      final ks = modelKeys[model] = {};
      m.forEachEntry((k, s) => ks[k] = KeySettings._read(s, colors));
    });
    for (final k in [
      ...keys.values,
      for (final m in modelKeys.values) ...m.values,
    ]) {
      if (k.style != null && !styles.containsKey(k.style)) {
        throw SkinFormatException(r'$.keys', 'unknown key style "${k.style}"');
      }
    }
    return Skin(
      id: r.string('id'),
      name: r.optString('name') ?? r.string('id'),
      models: [for (final m in r.list('models', optional: true)) m.asString()],
      colors: colors,
      keyStyles: styles,
      keys: keys,
      modelKeys: modelKeys,
      keyboards: keyboards,
      variants: variants,
      switches: switches,
      shortcuts: shortcuts,
    );
  }

  /// This skin with some colour tokens replaced (a theme, or the user's own
  /// colours). Key styles that use those tokens follow.
  Skin withColors(Map<String, int> overrides) {
    if (overrides.isEmpty) return this;
    final c = {...colors, ...overrides};
    return Skin(
      id: id,
      name: name,
      models: models,
      colors: c,
      keyStyles: {for (final e in keyStyles.entries) e.key: e.value.recolor(c)},
      keys: keys,
      modelKeys: modelKeys,
      keyboards: keyboards,
      variants: variants,
      switches: switches,
      shortcuts: shortcuts,
    );
  }

  /// This skin with the key settings of [model] applied.
  Skin forModel(String model) {
    final m = modelKeys[model];
    if (m == null) return this;
    return Skin(
      id: id,
      name: name,
      models: models,
      colors: colors,
      keyStyles: keyStyles,
      keys: {...keys, ...m},
      keyboards: keyboards,
      variants: variants,
      switches: switches,
      shortcuts: shortcuts,
    );
  }

  /// This skin with a region [id], [size] pixels high, under the region
  /// [after] in every column that holds it (an app's optional row of keys;
  /// the keyboards below give up the room).
  Skin withRegionBelow(String after, String id, double size) {
    LayoutNode edit(LayoutNode n) {
      if (n is! BoxNode) return n;
      return BoxNode(
        horizontal: n.horizontal,
        gap: n.gap,
        children: [
          for (final c in n.children) ...[
            LayoutItem(
              edit(c.node),
              flex: c.flex,
              size: c.size,
              minFraction: c.minFraction,
              maxFraction: c.maxFraction,
            ),
            if (!n.horizontal &&
                c.node is RegionNode &&
                (c.node as RegionNode).id == after)
              LayoutItem(RegionNode(id), size: size),
          ],
        ],
      );
    }

    return Skin(
      id: this.id,
      name: name,
      models: models,
      colors: colors,
      keyStyles: keyStyles,
      keys: keys,
      modelKeys: modelKeys,
      keyboards: keyboards,
      switches: switches,
      shortcuts: shortcuts,
      variants: [
        for (final v in variants)
          Variant(
            id: v.id,
            when: v.when,
            padding: v.padding,
            root: edit(v.root),
          ),
      ],
    );
  }

  /// The variant for [screen], or the last one if none matches.
  Variant variantFor(ScreenInfo screen) => variants.firstWhere(
    (v) => v.when.matches(screen),
    orElse: () => variants.last,
  );
}

/// How a key is painted. Sizes are fractions of the key face height.
class KeyStyle {
  const KeyStyle({
    this.face = 0xFF555B62,
    this.faceTop,
    this.legend = 0xFFF4F4F2,
    this.legendF = 0xFFE8A93A,
    this.legendG = 0xFF7DB7F0,
    this.radius = 6,
    this.primarySize = 0.42,
    this.primarySizeLong = 0.30,
    this.gSize = 0.22,
    this.fSize = 0.72,
    this.fMax = 0.34,
    this.gAbove = false,
    this.colorTokens = const {},
  });

  final int face;

  /// The colour tokens this style was read with (`face` → `key`), so a theme
  /// that changes a token recolours the keys too. See [Skin.withColors].
  final Map<String, String> colorTokens;

  /// Top of a vertical gradient; null for a flat face.
  final int? faceTop;
  final int legend, legendF, legendG;
  final double radius;

  /// Primary legend size; [primarySizeLong] for legends of 4+ characters.
  final double primarySize, primarySizeLong;

  /// g legend on the key front, as a fraction of the face height.
  final double gSize;

  /// f legend, as a fraction of the label strip height.
  final double fSize;

  /// Largest f legend, as a fraction of the face height (the default keeps
  /// it from outgrowing the key; a skin with roomy label strips raises it).
  final double fMax;

  /// The g legend above the key, right of the f legend (both in the label
  /// strip, each at the [fSize] size), instead of on the key front.
  final bool gAbove;

  static KeyStyle _read(_Reader r, Map<String, int> colors) {
    const d = KeyStyle();
    int? col(String k) => r.has(k) ? r.child(k).color(colors) : null;
    final tokens = <String, String>{
      for (final k in ['face', 'faceTop', 'legend', 'legendF', 'legendG'])
        if (r.has(k) && !r.child(k).asString().startsWith('#'))
          k: r.child(k).asString(),
    };
    return KeyStyle(
      colorTokens: tokens,
      face: col('face') ?? d.face,
      faceTop: col('faceTop'),
      legend: col('legend') ?? d.legend,
      legendF: col('legendF') ?? d.legendF,
      legendG: col('legendG') ?? d.legendG,
      radius: r.number('radius', optional: true) ?? d.radius,
      primarySize: r.fraction('primarySize') ?? d.primarySize,
      primarySizeLong: r.fraction('primarySizeLong') ?? d.primarySizeLong,
      gSize: r.fraction('gSize') ?? d.gSize,
      fSize: r.fraction('fSize') ?? d.fSize,
      fMax: r.fraction('fMax') ?? d.fMax,
      gAbove: r.optBool('gAbove') ?? d.gAbove,
    );
  }

  /// This style with [k]'s own colours (a flat face when it has one).
  KeyStyle _withKey(KeySettings k) => k.face == null && k.legend == null
      ? this
      : KeyStyle(
          colorTokens: colorTokens,
          face: k.face ?? face,
          faceTop: k.face == null ? faceTop : null,
          legend: k.legend ?? legend,
          legendF: legendF,
          legendG: legendG,
          radius: radius,
          primarySize: primarySize,
          primarySizeLong: primarySizeLong,
          gSize: gSize,
          fSize: fSize,
          fMax: fMax,
          gAbove: gAbove,
        );

  /// This style with its token colours taken from [colors].
  KeyStyle recolor(Map<String, int> colors) {
    int pick(String field, int current) =>
        colors[colorTokens[field]] ?? current;
    return KeyStyle(
      face: pick('face', face),
      faceTop: colorTokens['faceTop'] == null
          ? faceTop
          : colors[colorTokens['faceTop']] ?? faceTop,
      legend: pick('legend', legend),
      legendF: pick('legendF', legendF),
      legendG: pick('legendG', legendG),
      radius: radius,
      primarySize: primarySize,
      primarySizeLong: primarySizeLong,
      gSize: gSize,
      fSize: fSize,
      fMax: fMax,
      gAbove: gAbove,
      colorTokens: colorTokens,
    );
  }
}

/// Per-key overrides: style name, a replacement primary legend, an action
/// other than pressing the calculator key (e.g. "menu"), and this key's own
/// [face] and [legend] colours over its style's.
class KeySettings {
  const KeySettings({
    this.style,
    this.primary,
    this.action,
    this.face,
    this.legend,
    this.labelSpan,
  });
  final String? style;
  final String? primary;
  final String? action;
  final int? face, legend;

  /// How wide this key's label above may grow, in key widths, centred on
  /// the key (1 to 4): it takes only the free part of its neighbours'
  /// strips, with a gap from their labels. A look, not a behaviour.
  final double? labelSpan;

  static const _fields = {
    'style',
    'primary',
    'action',
    'face',
    'legend',
    'labelSpan',
  };

  static KeySettings _read(_Reader r, Map<String, int> colors) {
    // An unknown field would be ignored silently: refuse it instead.
    for (final k in r._map.keys) {
      if (!_fields.contains(k)) {
        throw SkinFormatException(
          r.pathOf(k),
          'a key takes ${_fields.join(', ')}',
        );
      }
    }
    return KeySettings(
      style: r.optString('style'),
      primary: r.optString('primary'),
      action: r.optString('action'),
      face: r.has('face') ? r.child('face').color(colors) : null,
      legend: r.has('legend') ? r.child('legend').color(colors) : null,
      labelSpan: r.within('labelSpan', 1, 4),
    );
  }
}

/// A heading over a run of keys in one row, as the real calculators print
/// CLEAR over Σ PRGM REG PREFIX: [text] is drawn once over the keys from
/// [first] to [last], with a line, and each key's label above loses its
/// leading "[text] ". Drawn only where every key of the run has such a
/// label in the model shown (a skin serves several models); otherwise the
/// keys show their labels as usual.
class LabelBracket {
  const LabelBracket(this.first, this.last, this.text);
  final String first, last, text;
}

/// A key grid. [grid] rows list key ids; '.' is an empty cell; a key
/// written in several adjacent cells spans them (like CSS grid areas).
class KeyboardDef {
  KeyboardDef({
    required this.rows,
    required this.columns,
    required this.cells,
    required this.keyAspect,
    required this.labelStrip,
    required this.labelMin,
    this.labelFace = 0,
    this.evenLabels = false,
    this.labelRule = 1,
    required this.gap,
    required this.minFace,
    this.brackets = const [],
  });

  final int rows, columns;

  /// Headings over runs of keys ([LabelBracket]).
  final List<LabelBracket> brackets;

  /// Key id → its cell span.
  final Map<String, GridSpan> cells;

  /// Preferred key face width ÷ height.
  final double keyAspect;

  /// Height of the f-label strip above each key, as a fraction of the cell
  /// width, and its minimum in pixels.
  final double labelStrip, labelMin;

  /// The strip is also at least this fraction of the key face height (0:
  /// no such floor). Where the keys are tall for their width (a tablet,
  /// where the keyboard has room), a strip that follows only the width
  /// leaves the f labels small next to the keys; this keeps them in
  /// proportion. To let the f labels reach `fMax` of the face, give at
  /// least fMax ÷ fSize.
  final double labelFace;

  /// Draw every label above the keys at one size (the smallest fitted one,
  /// never below the family floor), so long words don't shrink alone.
  final bool evenLabels;

  /// The family label rule this keyboard follows: 1 (sizes as fractions of
  /// the face) or 2 (sizes relative to the main legend, a
  /// gap of half a cap between labels, no label more than half a cap wider
  /// than its key). Both drawing and the checks follow it.
  final int labelRule;

  /// Gap between keys, as a fraction of the cell width.
  final double gap;

  /// Smallest acceptable key face height in pixels.
  final double minFace;

  static LabelBracket _bracket(_Reader b, Map<String, GridSpan> cells) {
    // As for keys: an unknown field is refused, not ignored.
    for (final k in b._map.keys) {
      if (k != 'keys' && k != 'text') {
        throw SkinFormatException(b.pathOf(k), 'a bracket takes keys, text');
      }
    }
    final keys = [for (final k in b.list('keys')) k.asString()];
    final text = b.string('text').trim();
    if (keys.length != 2) {
      throw SkinFormatException(
        b.pathOf('keys'),
        'expected the first and last key: ["32", "35"]',
      );
    }
    if (text.isEmpty) throw SkinFormatException(b.pathOf('text'), 'empty');
    if (text.length > 16) {
      throw SkinFormatException(b.pathOf('text'), 'at most 16 characters');
    }
    final a = cells[keys[0]], z = cells[keys[1]];
    for (final (i, c) in [(0, a), (1, z)]) {
      if (c == null) {
        throw SkinFormatException(
          '${b.pathOf('keys')}[$i]',
          'key "${keys[i]}" is not on this keyboard',
        );
      }
    }
    if (a!.row != z!.row || a.col > z.col) {
      throw SkinFormatException(
        b.pathOf('keys'),
        'the keys must be in one row, first to last',
      );
    }
    return LabelBracket(keys[0], keys[1], text);
  }

  static KeyboardDef _read(_Reader r) {
    final lines = [for (final l in r.list('grid')) l.asString()];
    final grid = [for (final l in lines) l.trim().split(RegExp(r'\s+'))];
    if (grid.isEmpty) throw SkinFormatException(r.pathOf('grid'), 'empty grid');
    final columns = grid.first.length;
    for (var i = 0; i < grid.length; i++) {
      if (grid[i].length != columns) {
        throw SkinFormatException(
          r.pathOf('grid[$i]'),
          'has ${grid[i].length} cells, the first row has $columns',
        );
      }
    }
    final cells = <String, GridSpan>{};
    for (var row = 0; row < grid.length; row++) {
      for (var col = 0; col < columns; col++) {
        final id = grid[row][col];
        if (id == '.' || cells.containsKey(id)) continue;
        var w = 1, h = 1;
        while (col + w < columns && grid[row][col + w] == id) {
          w++;
        }
        while (row + h < grid.length && grid[row + h][col] == id) {
          h++;
        }
        for (var y = 0; y < grid.length; y++) {
          for (var x = 0; x < columns; x++) {
            final inside = y >= row && y < row + h && x >= col && x < col + w;
            if ((grid[y][x] == id) != inside) {
              throw SkinFormatException(
                r.pathOf('grid'),
                'key "$id" does not form one rectangle',
              );
            }
          }
        }
        cells[id] = GridSpan(row, col, h, w);
      }
    }
    return KeyboardDef(
      rows: grid.length,
      columns: columns,
      cells: cells,
      // Finite and in range: a typo or an AI's change_skin cannot break
      // the layout (NaN, infinite or negative sizes).
      keyAspect: r.within('keyAspect', 0, 100, above: true) ?? 1.0,
      labelStrip: r.within('labelStrip', 0, 10) ?? 0.3,
      labelMin: r.within('labelMin', 0, 1000) ?? 13,
      // At most 2/3: the strip is at most 0.4 of the row.
      labelFace: r.within('labelFace', 0, 2 / 3) ?? 0,
      evenLabels: r.optBool('evenLabels') ?? false,
      labelRule: switch (r.number('labelRule', optional: true)) {
        null => 1,
        1 => 1,
        2 => 2,
        _ => throw SkinFormatException(
          r.pathOf('labelRule'),
          'expected 1 or 2',
        ),
      },
      gap: r.within('gap', 0, 0.9) ?? 0.07,
      minFace: r.within('minFace', 0, 1000) ?? 28,
      brackets: [
        for (final b in r.list('brackets', optional: true)) _bracket(b, cells),
      ],
    );
  }
}

class GridSpan {
  const GridSpan(this.row, this.col, this.rows, this.cols);
  final int row, col, rows, cols;
}

/// One layout of the skin, used when its [when] conditions hold.
class Variant {
  Variant({
    required this.id,
    required this.when,
    required this.padding,
    required this.root,
    this.maxWidthRatio,
  });
  final String id;
  final Conditions when;

  /// The calculator is at most this many times as wide as it is tall; on a
  /// wider screen it is centred with room on both sides (real proportions
  /// on a phone turned sideways).
  final double? maxWidthRatio;

  /// Margins inside the safe area.
  final SInsets padding;
  final LayoutNode root;

  static Variant _read(_Reader r, Map<String, KeyboardDef> keyboards) =>
      Variant(
        id: r.string('id'),
        when: r.has('when')
            ? Conditions._read(r.child('when'))
            : const Conditions(),
        padding: r.has('padding')
            ? r.child('padding').insets()
            : const SInsets.all(8),
        root: LayoutNode._read(r.child('layout'), keyboards),
        maxWidthRatio: r.number('maxWidthRatio', optional: true),
      );
}

/// Rules on the screen. Every given rule must hold; none means always.
class Conditions {
  const Conditions({
    this.minAspect,
    this.maxAspect,
    this.minWidth,
    this.maxWidth,
    this.minHeight,
    this.maxHeight,
    this.platforms,
    this.formFactors,
    this.postures,
    this.hinge,
  });

  /// `vertical` (a book opened sideways: left and right halves),
  /// `horizontal` (top and bottom halves) or `none`.
  final String? hinge;

  /// Bounds on height ÷ width.
  final double? minAspect, maxAspect;
  final double? minWidth, maxWidth, minHeight, maxHeight;
  final Set<String>? platforms;
  final Set<FormFactor>? formFactors;
  final Set<Posture>? postures;

  bool matches(ScreenInfo s) =>
      (minAspect == null || s.aspect >= minAspect!) &&
      (maxAspect == null || s.aspect < maxAspect!) &&
      (minWidth == null || s.width >= minWidth!) &&
      (maxWidth == null || s.width < maxWidth!) &&
      (minHeight == null || s.height >= minHeight!) &&
      (maxHeight == null || s.height < maxHeight!) &&
      (platforms == null || platforms!.contains(s.platform)) &&
      (formFactors == null || formFactors!.contains(s.formFactor)) &&
      (postures == null || postures!.contains(s.posture)) &&
      (hinge == null || hinge == _hingeOf(s));

  static String _hingeOf(ScreenInfo s) {
    final h = s.hinge;
    if (h == null) return 'none';
    return h.height >= h.width ? 'vertical' : 'horizontal';
  }

  static Conditions _read(_Reader r) {
    Set<T>? names<T extends Enum>(String k, List<T> values) => r.has(k)
        ? {
            for (final x in r.list(k))
              values.firstWhere(
                (v) => v.name == x.asString(),
                orElse: () => throw SkinFormatException(
                  x.path,
                  'unknown value "${x.asString()}"',
                ),
              ),
          }
        : null;
    return Conditions(
      minAspect: r.number('minAspect', optional: true),
      maxAspect: r.number('maxAspect', optional: true),
      minWidth: r.number('minWidth', optional: true),
      maxWidth: r.number('maxWidth', optional: true),
      minHeight: r.number('minHeight', optional: true),
      maxHeight: r.number('maxHeight', optional: true),
      platforms: r.has('platforms')
          ? {for (final x in r.list('platforms')) x.asString()}
          : null,
      formFactors: names('formFactors', FormFactor.values),
      postures: names('postures', Posture.values),
      hinge: switch (r.optString('hinge')) {
        null => null,
        final h when const {'vertical', 'horizontal', 'none'}.contains(h) => h,
        final h => throw SkinFormatException(
          r.pathOf('hinge'),
          'unknown value "$h" (vertical, horizontal or none)',
        ),
      },
    );
  }
}

/// A node of a variant's layout tree.
sealed class LayoutNode {
  const LayoutNode();

  static LayoutNode _read(_Reader r, Map<String, KeyboardDef> keyboards) {
    final type = r.string('type');
    switch (type) {
      case 'column' || 'row':
        return BoxNode(
          horizontal: type == 'row',
          splitAtHinge: r.optBool('splitAtHinge') ?? false,
          gap: r.number('gap', optional: true) ?? 0,
          children: [
            for (final c in r.list('children')) LayoutItem._read(c, keyboards),
          ],
        );
      case 'display':
        return RegionNode(r.optString('id') ?? 'display');
      case 'region':
        return RegionNode(r.string('id'));
      case 'spacer':
        return const SpacerNode();
      case 'switch':
        final ids = r.has('switches')
            ? [for (final x in r.list('switches')) x.asString()]
            : [r.string('switch')];
        return SwitchNode(ids, maxScale: r.number('maxScale', optional: true));
      case 'keyboard':
        final ref = r.string('keyboard');
        final kb = keyboards[ref];
        if (kb == null) {
          throw SkinFormatException(
            r.pathOf('keyboard'),
            'unknown keyboard "$ref"',
          );
        }
        return KeyboardNode(
          ref,
          kb,
          maxKeyWidth: r.number('maxKeyWidth', optional: true),
        );
      default:
        throw SkinFormatException(
          r.pathOf('type'),
          'unknown node type "$type"',
        );
    }
  }
}

/// Children laid out in a column (or a row), like a Flutter Column/Row.
class BoxNode extends LayoutNode {
  const BoxNode({
    required this.horizontal,
    required this.gap,
    required this.children,
    this.splitAtHinge = false,
  });
  final bool horizontal;

  /// With two children on a screen with a hinge or fold across the box:
  /// the first child takes the part before it, the second the part after,
  /// so nothing straddles the hinge.
  final bool splitAtHinge;
  final double gap;
  final List<LayoutItem> children;
}

/// A named rectangle the app fills (the display, a status line…).
class RegionNode extends LayoutNode {
  const RegionNode(this.id);
  final String id;
}

class SpacerNode extends LayoutNode {
  const SpacerNode();
}

/// Where a slide switch goes: the first of [ids] the model in use has
/// ([Skin.switchFor]); none leaves the place empty. The switch keeps its
/// natural size up to [maxScale] times it, at the end of the place (right
/// in a row), as on the real calculators where it stays small.
class SwitchNode extends LayoutNode {
  const SwitchNode(this.ids, {this.maxScale});
  final List<String> ids;
  final double? maxScale;
}

/// A slide switch: two or more [positions], the slider at one of them.
/// [state] names what it sets in the app ('programMode', 'angle'…): the
/// skin only draws it, the app binds it. [models] limits it to those
/// models (null: all). Colours are tokens or `#RRGGBB`, read from the skin
/// in use, so themes recolour them.
class SwitchDef {
  const SwitchDef({
    required this.id,
    required this.positions,
    required this.state,
    this.models,
    this.track = 'switchTrack',
    this.thumb = 'switchThumb',
    this.ink = 'legend',
  });

  final String id;
  final List<String> positions;
  final String state;
  final Set<String>? models;
  final String track, thumb, ink;

  /// Colours when the skin has no such token.
  static const trackDefault = 0xFF0E0E0E,
      thumbDefault = 0xFFBDBDBD,
      inkDefault = 0xFFFFFFFF;

  bool isFor(String model) => models == null || models!.contains(model);

  /// The position after [i], back to the first after the last (the `
  /// key, and a tap on the switch).
  int next(int i) => (i + 1) % positions.length;

  /// A colour of this switch in [skin]: a token name or `#RRGGBB`.
  static int colorIn(Skin skin, String c, int fallback) {
    if (!c.startsWith('#')) return skin.color(c, fallback);
    return _Reader(c, '').color();
  }

  int trackIn(Skin skin) => colorIn(skin, track, trackDefault);
  int thumbIn(Skin skin) => colorIn(skin, thumb, thumbDefault);
  int inkIn(Skin skin) => colorIn(skin, ink, inkDefault);

  static SwitchDef _read(String id, _Reader r, Map<String, int> colors) {
    final positions = [for (final x in r.list('positions')) x.asString()];
    if (positions.length < 2) {
      throw SkinFormatException(
        r.pathOf('positions'),
        'a switch needs at least two positions',
      );
    }
    String col(String k, String d) {
      if (!r.has(k)) return d;
      final v = r.child(k);
      v.color(colors); // a known token or a valid #RRGGBB
      return v.asString();
    }

    return SwitchDef(
      id: id,
      positions: positions,
      state: r.string('state'),
      models: r.has('models')
          ? {for (final x in r.list('models')) x.asString()}
          : null,
      track: col('track', 'switchTrack'),
      thumb: col('thumb', 'switchThumb'),
      ink: col('ink', 'legend'),
    );
  }
}

class KeyboardNode extends LayoutNode {
  const KeyboardNode(this.ref, this.def, {this.maxKeyWidth});
  final String ref;
  final KeyboardDef def;

  /// Widest a grid column may be (logical pixels): on a large screen the
  /// keyboard stays at a hand's size, centred, instead of giant keys.
  final double? maxKeyWidth;
}

/// A child of a [BoxNode] with its sizing rule along the box's direction.
///
/// [size]: fixed pixels. Otherwise a keyboard takes its natural size (keys
/// at their preferred aspect) and the others share the rest by [flex].
/// [minFraction] / [maxFraction] bound the child's share of the box.
class LayoutItem {
  const LayoutItem(
    this.node, {
    this.flex = 1,
    this.size,
    this.minFraction,
    this.maxFraction,
  });
  final LayoutNode node;
  final double flex;
  final double? size, minFraction, maxFraction;

  static LayoutItem _read(_Reader r, Map<String, KeyboardDef> keyboards) =>
      LayoutItem(
        LayoutNode._read(r, keyboards),
        flex: r.number('flex', optional: true) ?? 1,
        size: r.number('size', optional: true),
        minFraction: r.number('minFraction', optional: true),
        maxFraction: r.number('maxFraction', optional: true),
      );
}

// ------------------------------------------------------------- JSON reading

class _Reader {
  _Reader(this.value, this.path);
  final Object? value;
  final String path;

  String pathOf(String key) => '$path.$key';

  Map<String, Object?> get _map {
    final v = value;
    if (v is Map<String, Object?>) return v;
    throw SkinFormatException(path, 'expected an object');
  }

  bool has(String key) => _map.containsKey(key) && _map[key] != null;

  _Reader child(String key) {
    if (!has(key)) throw SkinFormatException(pathOf(key), 'missing');
    return _Reader(_map[key], pathOf(key));
  }

  _Reader? object(String key, {bool optional = false}) {
    if (!has(key)) {
      if (optional) return null;
      throw SkinFormatException(pathOf(key), 'missing');
    }
    final c = child(key);
    c._map;
    return c;
  }

  void forEachEntry(void Function(String key, _Reader value) f) {
    for (final e in _map.entries) {
      f(e.key, _Reader(e.value, pathOf(e.key)));
    }
  }

  List<_Reader> list(String key, {bool optional = false}) {
    if (!has(key)) {
      if (optional) return const [];
      throw SkinFormatException(pathOf(key), 'missing');
    }
    final v = _map[key];
    if (v is! List) throw SkinFormatException(pathOf(key), 'expected a list');
    return [
      for (var i = 0; i < v.length; i++) _Reader(v[i], '${pathOf(key)}[$i]'),
    ];
  }

  String asString() {
    final v = value;
    if (v is String) return v;
    throw SkinFormatException(path, 'expected a string');
  }

  String string(String key) => child(key).asString();

  String? optString(String key) => has(key) ? child(key).asString() : null;

  bool? optBool(String key) {
    if (!has(key)) return null;
    final v = _map[key];
    if (v is bool) return v;
    throw SkinFormatException(pathOf(key), 'expected true or false');
  }

  double? number(String key, {bool optional = false}) {
    if (!has(key)) {
      if (optional) return null;
      throw SkinFormatException(pathOf(key), 'missing');
    }
    final v = _map[key];
    if (v is num) return v.toDouble();
    throw SkinFormatException(pathOf(key), 'expected a number');
  }

  /// A finite number from [lo] to [hi] (above [lo] when [above]), or null
  /// when absent.
  double? within(String key, double lo, double hi, {bool above = false}) {
    final v = number(key, optional: true);
    if (v == null) return null;
    if (v.isFinite && (above ? v > lo : v >= lo) && v <= hi) return v;
    final bound = hi.isFinite ? 'to ${_short(hi)}' : 'or more';
    throw SkinFormatException(
      pathOf(key),
      'expected a number ${above ? 'above' : 'from'} ${_short(lo)} $bound',
    );
  }

  static String _short(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// A size given as a fraction of a height: above 0, at most 1.
  double? fraction(String key) {
    final v = number(key, optional: true);
    if (v == null || (v > 0 && v <= 1)) return v;
    throw SkinFormatException(pathOf(key), 'expected a fraction (0 to 1)');
  }

  int integer(String key) {
    final v = _map[key];
    if (v is int) return v;
    throw SkinFormatException(pathOf(key), 'expected an integer');
  }

  /// "#RRGGBB", "#AARRGGBB", or a colour token name from [tokens].
  int color([Map<String, int> tokens = const {}]) {
    final s = asString();
    if (!s.startsWith('#')) {
      final t = tokens[s];
      if (t == null) throw SkinFormatException(path, 'unknown colour "$s"');
      return t;
    }
    final hex = s.substring(1);
    final n = int.tryParse(hex, radix: 16);
    if (n == null || (hex.length != 6 && hex.length != 8)) {
      throw SkinFormatException(
        path,
        'bad colour "$s" (use #RRGGBB or #AARRGGBB)',
      );
    }
    return hex.length == 6 ? 0xFF000000 | n : n;
  }

  /// A number (all sides) or [left, top, right, bottom] / [horizontal, vertical].
  SInsets insets() {
    final v = value;
    if (v is num) return SInsets.all(v.toDouble());
    if (v is List && v.every((e) => e is num)) {
      final d = [for (final e in v) (e as num).toDouble()];
      if (d.length == 2) return SInsets(d[0], d[1], d[0], d[1]);
      if (d.length == 4) return SInsets(d[0], d[1], d[2], d[3]);
    }
    throw SkinFormatException(
      path,
      'expected a number or a list of 2 or 4 numbers',
    );
  }
}
