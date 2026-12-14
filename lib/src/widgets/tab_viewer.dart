import 'dart:async';
import 'dart:collection';

import 'package:material_ui/material_ui.dart';
import 'package:naples/src/generated/l10n/naples_localizations.dart';
import 'package:navy/navy.dart';

/// Callback that returns true if the tab can be closed, false to cancel closing.
typedef OnBeforeCloseCallback = Future<bool> Function();

class TabItem extends ChangeNotifier {
  final Widget body;
  final GlobalKey _bodyKey = GlobalKey();
  String? _title;
  String? _titleBadge;
  Color? _titleBadgeBackgroundColor;
  Color? _titleBadgeForegroundColor;
  String? _tooltip;
  IconData? _icon;
  int? _length;
  TabCollection? tabCollection;

  /// Whether the tab can be closed by the user. Defaults to true.
  final bool closeable;

  /// Callback invoked before closing the tab. Return false to prevent closing.
  OnBeforeCloseCallback? onBeforeClose;

  /// What this tab shows, for de-duplication: two tabs with equal identities
  /// show the same thing (the same record, the same file). [TabCollection.add]
  /// focuses the tab already open for an identity instead of opening a second
  /// one. Null (the default) means the tab is always added.
  final Object? identity;

  TabItem({
    required this.body,
    this._title,
    this._titleBadge,
    this._titleBadgeBackgroundColor,
    this._titleBadgeForegroundColor,
    this._tooltip,
    this._icon,
    this._length,
    this.closeable = true,
    this.tabCollection,
    this.onBeforeClose,
    this.identity,
  });

  String? get title => _title;
  set title(String? value) {
    if (_title != value) {
      _title = value;
      notifyListeners();
    }
  }

  String? get titleBadge => _titleBadge;
  set titleBadge(String? value) {
    if (_titleBadge != value) {
      _titleBadge = value;
      notifyListeners();
    }
  }

  Color? get titleBadgeBackgroundColor => _titleBadgeBackgroundColor;
  set titleBadgeBackgroundColor(Color? value) {
    if (_titleBadgeBackgroundColor != value) {
      _titleBadgeBackgroundColor = value;
      notifyListeners();
    }
  }

  Color? get titleBadgeForegroundColor => _titleBadgeForegroundColor;
  set titleBadgeForegroundColor(Color? value) {
    if (_titleBadgeForegroundColor != value) {
      _titleBadgeForegroundColor = value;
      notifyListeners();
    }
  }

  String? get tooltip => _tooltip;
  set tooltip(String? value) {
    if (_tooltip != value) {
      _tooltip = value;
      notifyListeners();
    }
  }

  IconData? get icon => _icon;
  set icon(IconData? value) {
    if (_icon != value) {
      _icon = value;
      notifyListeners();
    }
  }

  int? get length => _length;
  set length(int? value) {
    if (_length != value) {
      _length = value;
      notifyListeners();
    }
  }

  bool get isSelected => tabCollection?.currentItem == this;
}

class TabCollection extends ChangeNotifier {
  final List<TabItem> _items = [];
  final _selectionItemOrderIndexes = <int>[];

  /// A stack instead of tabs (see [TabViewer.stacked]): the current item is
  /// always the last one. Selecting an item, or adding one whose identity is
  /// already open, closes the items above it ([popTo]).
  bool stacked = false;

  TabItem? get currentItem {
    if (currentIndex == null) return null;
    if (_items.isEmpty) return null;
    return _items[currentIndex!];
  }

  int? get currentIndex =>
      _selectionItemOrderIndexes.isNotEmpty ? _selectionItemOrderIndexes.last : null;
  List<TabItem> get items => UnmodifiableListView(_items);

  void notifyIndexChange(int index) {
    if (_selectionItemOrderIndexes.isEmpty || _selectionItemOrderIndexes.last != index) {
      _selectionItemOrderIndexes.add(index);
    }
    notifyListeners();
  }

  /// Adds [tab] and makes it current — unless [TabItem.identity] is set and a
  /// tab with an equal identity is already open, in which case that tab is
  /// focused instead and [tab] is discarded (any unsaved work in the open tab
  /// is kept). Returns the tab that ended up current.
  TabItem add(TabItem tab) {
    final existing = tab.identity == null ? null : findByIdentity(tab.identity!);
    if (existing != null) {
      select(existing);
      return existing;
    }
    // A new page on a stack goes on top of the current one: anything left
    // above it is closed first (there is none when the stack is only pushed
    // and popped).
    if (stacked && currentIndex != null && currentIndex! < _items.length - 1) {
      unawaited(popTo(_items[currentIndex!]).then((popped) {
        if (popped) add(tab);
      }));
      return tab;
    }
    var newIndex = _items.length;
    _items.add(tab);
    tab.tabCollection = this;
    notifyIndexChange(newIndex);
    return tab;
  }

  /// The open tab whose [TabItem.identity] equals [identity], if any.
  TabItem? findByIdentity(Object identity) {
    for (final item in _items) {
      if (item.identity != null && item.identity == identity) return item;
    }
    return null;
  }

  /// Makes [tab] the current tab. Ignored when it is not in this collection.
  void select(TabItem tab) {
    final index = _items.indexOf(tab);
    if (index == -1) return;
    if (stacked) {
      unawaited(popTo(tab));
      return;
    }
    notifyIndexChange(index);
  }

  /// Closes, from the top down, every item above [tab], asking each one's
  /// [TabItem.onBeforeClose]; [tab] is then the current item. False when an
  /// item refused to close (the ones above it are closed already) or [tab]
  /// is not in this collection.
  Future<bool> popTo(TabItem tab) async {
    if (!_items.contains(tab)) return false;
    while (_items.isNotEmpty && _items.last != tab) {
      final top = _items.last;
      await remove(top);
      if (_items.contains(top)) return false;
    }
    final index = _items.indexOf(tab);
    if (index == -1) return false;
    notifyIndexChange(index);
    return true;
  }

  Future<void> remove(TabItem tab) async {
    var indexToRemove = _items.indexOf(tab);
    if (indexToRemove == -1) {
      return; // Not found
    }

    // Call onBeforeClose callback if present
    if (tab.onBeforeClose != null) {
      final shouldClose = await tab.onBeforeClose!();
      if (!shouldClose) return;
      // Re-lookup index after async gap — other removals may have shifted it
      indexToRemove = _items.indexOf(tab);
      if (indexToRemove == -1) return;
    }

    _items.removeAt(indexToRemove);
    _selectionItemOrderIndexes.removeWhere((x) => x == indexToRemove);

    // Update the indices in _selectionItemOrderIndexes
    for (int i = 0; i < _selectionItemOrderIndexes.length; i++) {
      if (_selectionItemOrderIndexes[i] > indexToRemove) {
        _selectionItemOrderIndexes[i]--;
      }
    }

    tab.tabCollection = null;
    tab.dispose(); // Clean up the TabItem ChangeNotifier
    notifyListeners();
  }

  Future<void> removeCurrent() async {
    if (currentItem == null) throw Exception('There is no current item');
    await remove(currentItem!);
  }

  int get length => _items.length;
}

class TabItemScope extends InheritedWidget {
  const TabItemScope({super.key, required super.child, required this.tabItem});

  final TabItem tabItem;

  @override
  bool updateShouldNotify(TabItemScope old) => old.tabItem != tabItem;

  static TabItem? of(BuildContext context) {
    final TabItemScope? scope = context.dependOnInheritedWidgetOfExactType<TabItemScope>();
    return scope?.tabItem;
  }
}

class _TabViewerScope extends InheritedWidget {
  const _TabViewerScope({required super.child, required this._tabbingViewerState});

  final TabViewerState _tabbingViewerState;

  @override
  bool updateShouldNotify(_TabViewerScope old) => false;
}

class TabViewer extends StatefulWidget {
  final FunctionOf1<Widget, Widget> builder;

  /// Shows the items as a stack of pages rather than tabs: no tab bar, only
  /// the current item (the others keep their state offstage), and adding an
  /// item opens it over the current one. [stackHeaderBuilder] draws what goes
  /// above the page (a way back), from the collection.
  final bool stacked;

  /// Above the current page when [stacked]; rebuilt whenever the collection
  /// or the current item changes. Null draws nothing.
  final Widget? Function(BuildContext context, TabCollection collection)? stackHeaderBuilder;

  /// The tab bar's height, divider included. Null keeps the bar at most 41
  /// px; a value fixes it, so the bar can line up with a header beside it.
  final double? tabBarHeight;

  const TabViewer({
    super.key,
    required this.builder,
    this.stacked = false,
    this.stackHeaderBuilder,
    this.tabBarHeight,
  });

  @override
  State<TabViewer> createState() => TabViewerState();

  static TabViewerState? of(BuildContext context) {
    final _TabViewerScope? scope = context.dependOnInheritedWidgetOfExactType<_TabViewerScope>();
    return scope?._tabbingViewerState;
  }
}

class TabViewerState extends State<TabViewer> with TickerProviderStateMixin {
  final TabCollection tabCollection = TabCollection();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    tabCollection.stacked = widget.stacked;
    tabCollection.addListener(_changeTabController);
    _tabController = TabController(vsync: this, length: tabCollection.length, initialIndex: 0);
    _tabController.addListener(notifyIndexChange);
  }

  void notifyIndexChange() {
    tabCollection.notifyIndexChange(_tabController.index);
  }

  void _changeTabController() {
    if (_tabController.length == tabCollection.length) {
      if (tabCollection.currentIndex != null &&
          _tabController.index != tabCollection.currentIndex) {
        _tabController.animateTo(tabCollection.currentIndex!);
      }
      return;
    }

    _tabController.removeListener(notifyIndexChange);
    final oldController = _tabController;
    _tabController = TabController(
      vsync: this,
      length: tabCollection.length,
      initialIndex: tabCollection.currentIndex ?? 0,
    );
    _tabController.addListener(notifyIndexChange);
    // Dispose old controller and trigger rebuild after the frame to avoid layout mutation issues
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tabCollection.removeListener(_changeTabController);
    _tabController.removeListener(notifyIndexChange);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stacked) {
      return _TabViewerScope(tabbingViewerState: this, child: widget.builder(_buildStack(context)));
    }
    return _TabViewerScope(
      tabbingViewerState: this,
      child: widget.builder(
        Column(
          children: [
            ConstrainedBox(
              constraints: widget.tabBarHeight == null
                  ? const BoxConstraints(maxHeight: 41)
                  : BoxConstraints.tightFor(height: widget.tabBarHeight),
              child: TabBar(
                controller: _tabController,
                tabs: tabCollection.items.map<Widget>((x) => _getTab(x)).toList(),
                labelPadding: const EdgeInsets.symmetric(horizontal: 10.0),
                isScrollable: true,
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: tabCollection.items.map((e) {
                  return KeyedSubtree(
                    key: e._bodyKey,
                    child: TabItemScope(tabItem: e, child: e.body),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStack(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tabCollection, ?tabCollection.currentItem]),
      builder: (context, _) {
        final items = tabCollection.items;
        final index = tabCollection.currentIndex ?? 0;
        final header = widget.stackHeaderBuilder?.call(context, tabCollection);
        return Column(
          children: [
            ?header,
            Expanded(
              child: IndexedStack(
                index: items.isEmpty ? null : index.clamp(0, items.length - 1),
                sizing: StackFit.expand,
                children: [
                  for (final (i, e) in items.indexed)
                    KeyedSubtree(
                      key: e._bodyKey,
                      // Offstage pages keep their state but neither tick nor take focus.
                      child: TickerMode(
                        enabled: i == index,
                        child: TabItemScope(tabItem: e, child: e.body),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget? _getIconWidget(TabItem tab) {
    if (tab.icon == null) return null;
    var icon = Icon(tab.icon, size: 18, color: Theme.of(context).colorScheme.secondary);
    // If length is not null, show a badge with the count (extra right padding
    // leaves room for the badge to overhang the icon)
    return Padding(
      padding: EdgeInsets.only(left: 4, right: tab.length == null ? 8 : 18),
      child: tab.length == null
          ? icon
          : Badge.count(
              count: tab.length!,
              child: icon,
            ),
    );
  }

  /// The widest a tab's title gets; a longer one ends in «…» (its full text
  /// belongs in [TabItem.tooltip]). Keeps one long record name from pushing
  /// the other tabs out of view.
  static const double _maxTitleWidth = 240;

  Widget _getTitleWidget(TabItem tab) {
    Widget title = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxTitleWidth),
      child: Text(
        tab.title ?? '',
        style: const TextStyle(fontSize: 12),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      ),
    );
    // If titleBadge is not null, show a badge with the count
    return tab.titleBadge == null
        ? title
        : Padding(
            padding: const EdgeInsets.only(right: 40),
            child: Badge(
              offset: const Offset(18, -4),
              label: Text(tab.titleBadge!),
              backgroundColor: tab.titleBadgeBackgroundColor,
              textColor: tab.titleBadgeForegroundColor,
              child: title,
            ),
          );
  }

  void _showTabContextMenu(BuildContext context, TabItem tab, Offset position) {
    final RenderBox overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final tabIndex = tabCollection.items.indexOf(tab);
    final isCloseable = tab.closeable;
    final hasCloseableItemsToRight =
        tabIndex != -1 && tabCollection.items.skip(tabIndex + 1).any((item) => item.closeable);
    final hasOtherCloseableItems = tabCollection.items
        .where((item) => item != tab)
        .any((item) => item.closeable);
    // Labels follow the app locale; English when the host app installs no
    // NaplesLocalizations delegate.
    final l10n = NaplesLocalizations.of(context);

    showMenu(
      context: context,
      position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        PopupMenuItem(
          height: 32,
          enabled: isCloseable,
          onTap: isCloseable
              ? () {
                  tabCollection.remove(tab);
                }
              : null,
          child: Text(
            l10n?.close ?? 'Close',
            style: TextStyle(fontSize: 13, color: isCloseable ? null : Colors.grey),
          ),
        ),
        PopupMenuItem(
          height: 32,
          enabled: hasOtherCloseableItems,
          onTap: hasOtherCloseableItems
              ? () {
                  final itemsToRemove = tabCollection.items
                      .where((item) => item != tab && item.closeable)
                      .toList();
                  for (var item in itemsToRemove) {
                    tabCollection.remove(item);
                  }
                }
              : null,
          child: Text(
            l10n?.closeOthers ?? 'Close others',
            style: TextStyle(fontSize: 13, color: hasOtherCloseableItems ? null : Colors.grey),
          ),
        ),
        PopupMenuItem(
          height: 32,
          enabled: hasCloseableItemsToRight,
          onTap: hasCloseableItemsToRight
              ? () {
                  final itemsToRemove = tabCollection.items
                      .skip(tabIndex + 1)
                      .where((item) => item.closeable)
                      .toList();
                  for (var item in itemsToRemove) {
                    tabCollection.remove(item);
                  }
                }
              : null,
          child: Text(
            l10n?.closeToTheRight ?? 'Close to the right',
            style: TextStyle(fontSize: 13, color: hasCloseableItemsToRight ? null : Colors.grey),
          ),
        ),
        PopupMenuItem(
          height: 32,
          enabled: tabCollection.items.any((item) => item.closeable),
          onTap: () {
            final itemsToRemove = tabCollection.items.where((item) => item.closeable).toList();
            for (var item in itemsToRemove) {
              tabCollection.remove(item);
            }
          },
          child: Text(
            l10n?.closeAll ?? 'Close all',
            style: TextStyle(
              fontSize: 13,
              color: tabCollection.items.any((item) => item.closeable) ? null : Colors.grey,
            ),
          ),
        ),
      ],
    );
  }

  Widget _getTab(TabItem tab) {
    // Wrap in ListenableBuilder to rebuild when TabItem properties change
    return ListenableBuilder(
      listenable: tab,
      builder: (context, child) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onSecondaryTapDown: (details) {
              _showTabContextMenu(context, tab, details.globalPosition);
            },
            child: Tab(
              child: _TabContent(
                tab: tab,
                tabCollection: tabCollection,
                getIconWidget: _getIconWidget,
                getTitleWidget: _getTitleWidget,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabContent extends StatefulWidget {
  final TabItem tab;
  final TabCollection tabCollection;
  final Widget? Function(TabItem) getIconWidget;
  final Widget Function(TabItem) getTitleWidget;

  const _TabContent({
    required this.tab,
    required this.tabCollection,
    required this.getIconWidget,
    required this.getTitleWidget,
  });

  @override
  State<_TabContent> createState() => _TabContentState();
}

class _TabContentState extends State<_TabContent> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.tab.isSelected;
    final isCloseable = widget.tab.closeable;
    final showCloseButton = isCloseable && (isSelected || _isHovered);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          widget.getIconWidget(widget.tab) ?? const SizedBox(),
          widget.tab.tooltip != null && widget.tab.tooltip!.isNotEmpty && !isSelected
              ? Tooltip(message: widget.tab.tooltip!, child: widget.getTitleWidget(widget.tab))
              : widget.getTitleWidget(widget.tab),
          if (showCloseButton)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: SizedBox(
                width: 18,
                height: 18,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.close, size: 13),
                  style: IconButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    minimumSize: const Size(18, 18),
                    maximumSize: const Size(18, 18),
                  ),
                  onPressed: () {
                    widget.tabCollection.remove(widget.tab);
                  },
                ),
              ),
            )
          else
            const SizedBox(width: 22), // Reserve space for the close button
        ],
      ),
    );
  }
}
