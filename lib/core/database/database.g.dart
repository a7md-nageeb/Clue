// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ItemsTable extends Items with TableInfo<$ItemsTable, Item> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _searchTitleMeta = const VerificationMeta(
    'searchTitle',
  );
  @override
  late final GeneratedColumn<String> searchTitle = GeneratedColumn<String>(
    'search_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _searchContentMeta = const VerificationMeta(
    'searchContent',
  );
  @override
  late final GeneratedColumn<String> searchContent = GeneratedColumn<String>(
    'search_content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isPinnedMeta = const VerificationMeta(
    'isPinned',
  );
  @override
  late final GeneratedColumn<bool> isPinned = GeneratedColumn<bool>(
    'is_pinned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_pinned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _showInMenuBarMeta = const VerificationMeta(
    'showInMenuBar',
  );
  @override
  late final GeneratedColumn<bool> showInMenuBar = GeneratedColumn<bool>(
    'show_in_menu_bar',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_in_menu_bar" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _showArchivedInMenuBarMeta =
      const VerificationMeta('showArchivedInMenuBar');
  @override
  late final GeneratedColumn<bool> showArchivedInMenuBar =
      GeneratedColumn<bool>(
        'show_archived_in_menu_bar',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("show_archived_in_menu_bar" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<DateTime> deletedAt = GeneratedColumn<DateTime>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<DateTime> archivedAt = GeneratedColumn<DateTime>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverRevisionMeta = const VerificationMeta(
    'serverRevision',
  );
  @override
  late final GeneratedColumn<int> serverRevision = GeneratedColumn<int>(
    'server_revision',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    title,
    content,
    searchTitle,
    searchContent,
    icon,
    isPinned,
    showInMenuBar,
    showArchivedInMenuBar,
    createdAt,
    updatedAt,
    deletedAt,
    archivedAt,
    serverRevision,
    syncStatus,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'items';
  @override
  VerificationContext validateIntegrity(
    Insertable<Item> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('search_title')) {
      context.handle(
        _searchTitleMeta,
        searchTitle.isAcceptableOrUnknown(
          data['search_title']!,
          _searchTitleMeta,
        ),
      );
    }
    if (data.containsKey('search_content')) {
      context.handle(
        _searchContentMeta,
        searchContent.isAcceptableOrUnknown(
          data['search_content']!,
          _searchContentMeta,
        ),
      );
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('is_pinned')) {
      context.handle(
        _isPinnedMeta,
        isPinned.isAcceptableOrUnknown(data['is_pinned']!, _isPinnedMeta),
      );
    }
    if (data.containsKey('show_in_menu_bar')) {
      context.handle(
        _showInMenuBarMeta,
        showInMenuBar.isAcceptableOrUnknown(
          data['show_in_menu_bar']!,
          _showInMenuBarMeta,
        ),
      );
    }
    if (data.containsKey('show_archived_in_menu_bar')) {
      context.handle(
        _showArchivedInMenuBarMeta,
        showArchivedInMenuBar.isAcceptableOrUnknown(
          data['show_archived_in_menu_bar']!,
          _showArchivedInMenuBarMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('server_revision')) {
      context.handle(
        _serverRevisionMeta,
        serverRevision.isAcceptableOrUnknown(
          data['server_revision']!,
          _serverRevisionMeta,
        ),
      );
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    } else if (isInserting) {
      context.missing(_syncStatusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Item map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Item(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      searchTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search_title'],
      )!,
      searchContent: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search_content'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      isPinned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_pinned'],
      )!,
      showInMenuBar: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_in_menu_bar'],
      )!,
      showArchivedInMenuBar: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_archived_in_menu_bar'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deleted_at'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}archived_at'],
      ),
      serverRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_revision'],
      ),
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
    );
  }

  @override
  $ItemsTable createAlias(String alias) {
    return $ItemsTable(attachedDatabase, alias);
  }
}

class Item extends DataClass implements Insertable<Item> {
  final String id;
  final String? userId;
  final String title;
  final String content;
  final String searchTitle;
  final String searchContent;
  final String? icon;
  final bool isPinned;
  final bool showInMenuBar;
  final bool showArchivedInMenuBar;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? archivedAt;
  final int? serverRevision;
  final String syncStatus;
  const Item({
    required this.id,
    this.userId,
    required this.title,
    required this.content,
    required this.searchTitle,
    required this.searchContent,
    this.icon,
    required this.isPinned,
    required this.showInMenuBar,
    required this.showArchivedInMenuBar,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.archivedAt,
    this.serverRevision,
    required this.syncStatus,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<String>(userId);
    }
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['search_title'] = Variable<String>(searchTitle);
    map['search_content'] = Variable<String>(searchContent);
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    map['is_pinned'] = Variable<bool>(isPinned);
    map['show_in_menu_bar'] = Variable<bool>(showInMenuBar);
    map['show_archived_in_menu_bar'] = Variable<bool>(showArchivedInMenuBar);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<DateTime>(deletedAt);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<DateTime>(archivedAt);
    }
    if (!nullToAbsent || serverRevision != null) {
      map['server_revision'] = Variable<int>(serverRevision);
    }
    map['sync_status'] = Variable<String>(syncStatus);
    return map;
  }

  ItemsCompanion toCompanion(bool nullToAbsent) {
    return ItemsCompanion(
      id: Value(id),
      userId: userId == null && nullToAbsent
          ? const Value.absent()
          : Value(userId),
      title: Value(title),
      content: Value(content),
      searchTitle: Value(searchTitle),
      searchContent: Value(searchContent),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      isPinned: Value(isPinned),
      showInMenuBar: Value(showInMenuBar),
      showArchivedInMenuBar: Value(showArchivedInMenuBar),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      serverRevision: serverRevision == null && nullToAbsent
          ? const Value.absent()
          : Value(serverRevision),
      syncStatus: Value(syncStatus),
    );
  }

  factory Item.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Item(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String?>(json['userId']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      searchTitle: serializer.fromJson<String>(json['searchTitle']),
      searchContent: serializer.fromJson<String>(json['searchContent']),
      icon: serializer.fromJson<String?>(json['icon']),
      isPinned: serializer.fromJson<bool>(json['isPinned']),
      showInMenuBar: serializer.fromJson<bool>(json['showInMenuBar']),
      showArchivedInMenuBar: serializer.fromJson<bool>(
        json['showArchivedInMenuBar'],
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      deletedAt: serializer.fromJson<DateTime?>(json['deletedAt']),
      archivedAt: serializer.fromJson<DateTime?>(json['archivedAt']),
      serverRevision: serializer.fromJson<int?>(json['serverRevision']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'userId': serializer.toJson<String?>(userId),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'searchTitle': serializer.toJson<String>(searchTitle),
      'searchContent': serializer.toJson<String>(searchContent),
      'icon': serializer.toJson<String?>(icon),
      'isPinned': serializer.toJson<bool>(isPinned),
      'showInMenuBar': serializer.toJson<bool>(showInMenuBar),
      'showArchivedInMenuBar': serializer.toJson<bool>(showArchivedInMenuBar),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'deletedAt': serializer.toJson<DateTime?>(deletedAt),
      'archivedAt': serializer.toJson<DateTime?>(archivedAt),
      'serverRevision': serializer.toJson<int?>(serverRevision),
      'syncStatus': serializer.toJson<String>(syncStatus),
    };
  }

  Item copyWith({
    String? id,
    Value<String?> userId = const Value.absent(),
    String? title,
    String? content,
    String? searchTitle,
    String? searchContent,
    Value<String?> icon = const Value.absent(),
    bool? isPinned,
    bool? showInMenuBar,
    bool? showArchivedInMenuBar,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> deletedAt = const Value.absent(),
    Value<DateTime?> archivedAt = const Value.absent(),
    Value<int?> serverRevision = const Value.absent(),
    String? syncStatus,
  }) => Item(
    id: id ?? this.id,
    userId: userId.present ? userId.value : this.userId,
    title: title ?? this.title,
    content: content ?? this.content,
    searchTitle: searchTitle ?? this.searchTitle,
    searchContent: searchContent ?? this.searchContent,
    icon: icon.present ? icon.value : this.icon,
    isPinned: isPinned ?? this.isPinned,
    showInMenuBar: showInMenuBar ?? this.showInMenuBar,
    showArchivedInMenuBar: showArchivedInMenuBar ?? this.showArchivedInMenuBar,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    serverRevision: serverRevision.present
        ? serverRevision.value
        : this.serverRevision,
    syncStatus: syncStatus ?? this.syncStatus,
  );
  Item copyWithCompanion(ItemsCompanion data) {
    return Item(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      searchTitle: data.searchTitle.present
          ? data.searchTitle.value
          : this.searchTitle,
      searchContent: data.searchContent.present
          ? data.searchContent.value
          : this.searchContent,
      icon: data.icon.present ? data.icon.value : this.icon,
      isPinned: data.isPinned.present ? data.isPinned.value : this.isPinned,
      showInMenuBar: data.showInMenuBar.present
          ? data.showInMenuBar.value
          : this.showInMenuBar,
      showArchivedInMenuBar: data.showArchivedInMenuBar.present
          ? data.showArchivedInMenuBar.value
          : this.showArchivedInMenuBar,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      serverRevision: data.serverRevision.present
          ? data.serverRevision.value
          : this.serverRevision,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Item(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('searchTitle: $searchTitle, ')
          ..write('searchContent: $searchContent, ')
          ..write('icon: $icon, ')
          ..write('isPinned: $isPinned, ')
          ..write('showInMenuBar: $showInMenuBar, ')
          ..write('showArchivedInMenuBar: $showArchivedInMenuBar, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('serverRevision: $serverRevision, ')
          ..write('syncStatus: $syncStatus')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    title,
    content,
    searchTitle,
    searchContent,
    icon,
    isPinned,
    showInMenuBar,
    showArchivedInMenuBar,
    createdAt,
    updatedAt,
    deletedAt,
    archivedAt,
    serverRevision,
    syncStatus,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Item &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.title == this.title &&
          other.content == this.content &&
          other.searchTitle == this.searchTitle &&
          other.searchContent == this.searchContent &&
          other.icon == this.icon &&
          other.isPinned == this.isPinned &&
          other.showInMenuBar == this.showInMenuBar &&
          other.showArchivedInMenuBar == this.showArchivedInMenuBar &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.archivedAt == this.archivedAt &&
          other.serverRevision == this.serverRevision &&
          other.syncStatus == this.syncStatus);
}

class ItemsCompanion extends UpdateCompanion<Item> {
  final Value<String> id;
  final Value<String?> userId;
  final Value<String> title;
  final Value<String> content;
  final Value<String> searchTitle;
  final Value<String> searchContent;
  final Value<String?> icon;
  final Value<bool> isPinned;
  final Value<bool> showInMenuBar;
  final Value<bool> showArchivedInMenuBar;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> deletedAt;
  final Value<DateTime?> archivedAt;
  final Value<int?> serverRevision;
  final Value<String> syncStatus;
  final Value<int> rowid;
  const ItemsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.searchTitle = const Value.absent(),
    this.searchContent = const Value.absent(),
    this.icon = const Value.absent(),
    this.isPinned = const Value.absent(),
    this.showInMenuBar = const Value.absent(),
    this.showArchivedInMenuBar = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.serverRevision = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemsCompanion.insert({
    required String id,
    this.userId = const Value.absent(),
    required String title,
    required String content,
    this.searchTitle = const Value.absent(),
    this.searchContent = const Value.absent(),
    this.icon = const Value.absent(),
    this.isPinned = const Value.absent(),
    this.showInMenuBar = const Value.absent(),
    this.showArchivedInMenuBar = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.deletedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.serverRevision = const Value.absent(),
    required String syncStatus,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       content = Value(content),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       syncStatus = Value(syncStatus);
  static Insertable<Item> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? title,
    Expression<String>? content,
    Expression<String>? searchTitle,
    Expression<String>? searchContent,
    Expression<String>? icon,
    Expression<bool>? isPinned,
    Expression<bool>? showInMenuBar,
    Expression<bool>? showArchivedInMenuBar,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? deletedAt,
    Expression<DateTime>? archivedAt,
    Expression<int>? serverRevision,
    Expression<String>? syncStatus,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (searchTitle != null) 'search_title': searchTitle,
      if (searchContent != null) 'search_content': searchContent,
      if (icon != null) 'icon': icon,
      if (isPinned != null) 'is_pinned': isPinned,
      if (showInMenuBar != null) 'show_in_menu_bar': showInMenuBar,
      if (showArchivedInMenuBar != null)
        'show_archived_in_menu_bar': showArchivedInMenuBar,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (serverRevision != null) 'server_revision': serverRevision,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemsCompanion copyWith({
    Value<String>? id,
    Value<String?>? userId,
    Value<String>? title,
    Value<String>? content,
    Value<String>? searchTitle,
    Value<String>? searchContent,
    Value<String?>? icon,
    Value<bool>? isPinned,
    Value<bool>? showInMenuBar,
    Value<bool>? showArchivedInMenuBar,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? deletedAt,
    Value<DateTime?>? archivedAt,
    Value<int?>? serverRevision,
    Value<String>? syncStatus,
    Value<int>? rowid,
  }) {
    return ItemsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      content: content ?? this.content,
      searchTitle: searchTitle ?? this.searchTitle,
      searchContent: searchContent ?? this.searchContent,
      icon: icon ?? this.icon,
      isPinned: isPinned ?? this.isPinned,
      showInMenuBar: showInMenuBar ?? this.showInMenuBar,
      showArchivedInMenuBar:
          showArchivedInMenuBar ?? this.showArchivedInMenuBar,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      archivedAt: archivedAt ?? this.archivedAt,
      serverRevision: serverRevision ?? this.serverRevision,
      syncStatus: syncStatus ?? this.syncStatus,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (searchTitle.present) {
      map['search_title'] = Variable<String>(searchTitle.value);
    }
    if (searchContent.present) {
      map['search_content'] = Variable<String>(searchContent.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (isPinned.present) {
      map['is_pinned'] = Variable<bool>(isPinned.value);
    }
    if (showInMenuBar.present) {
      map['show_in_menu_bar'] = Variable<bool>(showInMenuBar.value);
    }
    if (showArchivedInMenuBar.present) {
      map['show_archived_in_menu_bar'] = Variable<bool>(
        showArchivedInMenuBar.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<DateTime>(deletedAt.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<DateTime>(archivedAt.value);
    }
    if (serverRevision.present) {
      map['server_revision'] = Variable<int>(serverRevision.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('searchTitle: $searchTitle, ')
          ..write('searchContent: $searchContent, ')
          ..write('icon: $icon, ')
          ..write('isPinned: $isPinned, ')
          ..write('showInMenuBar: $showInMenuBar, ')
          ..write('showArchivedInMenuBar: $showArchivedInMenuBar, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('serverRevision: $serverRevision, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ItemSyncCheckpointsTable extends ItemSyncCheckpoints
    with TableInfo<$ItemSyncCheckpointsTable, ItemSyncCheckpoint> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemSyncCheckpointsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cursorMeta = const VerificationMeta('cursor');
  @override
  late final GeneratedColumn<int> cursor = GeneratedColumn<int>(
    'cursor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [userId, cursor];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'item_sync_checkpoints';
  @override
  VerificationContext validateIntegrity(
    Insertable<ItemSyncCheckpoint> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('cursor')) {
      context.handle(
        _cursorMeta,
        cursor.isAcceptableOrUnknown(data['cursor']!, _cursorMeta),
      );
    } else if (isInserting) {
      context.missing(_cursorMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {userId};
  @override
  ItemSyncCheckpoint map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ItemSyncCheckpoint(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      cursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cursor'],
      )!,
    );
  }

  @override
  $ItemSyncCheckpointsTable createAlias(String alias) {
    return $ItemSyncCheckpointsTable(attachedDatabase, alias);
  }
}

class ItemSyncCheckpoint extends DataClass
    implements Insertable<ItemSyncCheckpoint> {
  final String userId;
  final int cursor;
  const ItemSyncCheckpoint({required this.userId, required this.cursor});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['cursor'] = Variable<int>(cursor);
    return map;
  }

  ItemSyncCheckpointsCompanion toCompanion(bool nullToAbsent) {
    return ItemSyncCheckpointsCompanion(
      userId: Value(userId),
      cursor: Value(cursor),
    );
  }

  factory ItemSyncCheckpoint.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ItemSyncCheckpoint(
      userId: serializer.fromJson<String>(json['userId']),
      cursor: serializer.fromJson<int>(json['cursor']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'userId': serializer.toJson<String>(userId),
      'cursor': serializer.toJson<int>(cursor),
    };
  }

  ItemSyncCheckpoint copyWith({String? userId, int? cursor}) =>
      ItemSyncCheckpoint(
        userId: userId ?? this.userId,
        cursor: cursor ?? this.cursor,
      );
  ItemSyncCheckpoint copyWithCompanion(ItemSyncCheckpointsCompanion data) {
    return ItemSyncCheckpoint(
      userId: data.userId.present ? data.userId.value : this.userId,
      cursor: data.cursor.present ? data.cursor.value : this.cursor,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ItemSyncCheckpoint(')
          ..write('userId: $userId, ')
          ..write('cursor: $cursor')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(userId, cursor);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ItemSyncCheckpoint &&
          other.userId == this.userId &&
          other.cursor == this.cursor);
}

class ItemSyncCheckpointsCompanion extends UpdateCompanion<ItemSyncCheckpoint> {
  final Value<String> userId;
  final Value<int> cursor;
  final Value<int> rowid;
  const ItemSyncCheckpointsCompanion({
    this.userId = const Value.absent(),
    this.cursor = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemSyncCheckpointsCompanion.insert({
    required String userId,
    required int cursor,
    this.rowid = const Value.absent(),
  }) : userId = Value(userId),
       cursor = Value(cursor);
  static Insertable<ItemSyncCheckpoint> custom({
    Expression<String>? userId,
    Expression<int>? cursor,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (cursor != null) 'cursor': cursor,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemSyncCheckpointsCompanion copyWith({
    Value<String>? userId,
    Value<int>? cursor,
    Value<int>? rowid,
  }) {
    return ItemSyncCheckpointsCompanion(
      userId: userId ?? this.userId,
      cursor: cursor ?? this.cursor,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (cursor.present) {
      map['cursor'] = Variable<int>(cursor.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemSyncCheckpointsCompanion(')
          ..write('userId: $userId, ')
          ..write('cursor: $cursor, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ItemsTable items = $ItemsTable(this);
  late final $ItemSyncCheckpointsTable itemSyncCheckpoints =
      $ItemSyncCheckpointsTable(this);
  late final Index itemsActiveOrder = Index(
    'items_active_order',
    'CREATE INDEX items_active_order ON items (user_id, is_pinned DESC, created_at DESC) WHERE deleted_at IS NULL AND archived_at IS NULL',
  );
  late final Index itemsArchiveOrder = Index(
    'items_archive_order',
    'CREATE INDEX items_archive_order ON items (user_id, archived_at DESC) WHERE deleted_at IS NULL AND archived_at IS NOT NULL',
  );
  late final Index itemsPendingSync = Index(
    'items_pending_sync',
    'CREATE INDEX items_pending_sync ON items (user_id) WHERE sync_status != \'synced\'',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    items,
    itemSyncCheckpoints,
    itemsActiveOrder,
    itemsArchiveOrder,
    itemsPendingSync,
  ];
}

typedef $$ItemsTableCreateCompanionBuilder =
    ItemsCompanion Function({
      required String id,
      Value<String?> userId,
      required String title,
      required String content,
      Value<String> searchTitle,
      Value<String> searchContent,
      Value<String?> icon,
      Value<bool> isPinned,
      Value<bool> showInMenuBar,
      Value<bool> showArchivedInMenuBar,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<DateTime?> deletedAt,
      Value<DateTime?> archivedAt,
      Value<int?> serverRevision,
      required String syncStatus,
      Value<int> rowid,
    });
typedef $$ItemsTableUpdateCompanionBuilder =
    ItemsCompanion Function({
      Value<String> id,
      Value<String?> userId,
      Value<String> title,
      Value<String> content,
      Value<String> searchTitle,
      Value<String> searchContent,
      Value<String?> icon,
      Value<bool> isPinned,
      Value<bool> showInMenuBar,
      Value<bool> showArchivedInMenuBar,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<DateTime?> deletedAt,
      Value<DateTime?> archivedAt,
      Value<int?> serverRevision,
      Value<String> syncStatus,
      Value<int> rowid,
    });

class $$ItemsTableFilterComposer extends Composer<_$AppDatabase, $ItemsTable> {
  $$ItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get searchTitle => $composableBuilder(
    column: $table.searchTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get searchContent => $composableBuilder(
    column: $table.searchContent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPinned => $composableBuilder(
    column: $table.isPinned,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showInMenuBar => $composableBuilder(
    column: $table.showInMenuBar,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showArchivedInMenuBar => $composableBuilder(
    column: $table.showArchivedInMenuBar,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverRevision => $composableBuilder(
    column: $table.serverRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $ItemsTable> {
  $$ItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get searchTitle => $composableBuilder(
    column: $table.searchTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get searchContent => $composableBuilder(
    column: $table.searchContent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPinned => $composableBuilder(
    column: $table.isPinned,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showInMenuBar => $composableBuilder(
    column: $table.showInMenuBar,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showArchivedInMenuBar => $composableBuilder(
    column: $table.showArchivedInMenuBar,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverRevision => $composableBuilder(
    column: $table.serverRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ItemsTable> {
  $$ItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get searchTitle => $composableBuilder(
    column: $table.searchTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get searchContent => $composableBuilder(
    column: $table.searchContent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<bool> get isPinned =>
      $composableBuilder(column: $table.isPinned, builder: (column) => column);

  GeneratedColumn<bool> get showInMenuBar => $composableBuilder(
    column: $table.showInMenuBar,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get showArchivedInMenuBar => $composableBuilder(
    column: $table.showArchivedInMenuBar,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get serverRevision => $composableBuilder(
    column: $table.serverRevision,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );
}

class $$ItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ItemsTable,
          Item,
          $$ItemsTableFilterComposer,
          $$ItemsTableOrderingComposer,
          $$ItemsTableAnnotationComposer,
          $$ItemsTableCreateCompanionBuilder,
          $$ItemsTableUpdateCompanionBuilder,
          (Item, BaseReferences<_$AppDatabase, $ItemsTable, Item>),
          Item,
          PrefetchHooks Function()
        > {
  $$ItemsTableTableManager(_$AppDatabase db, $ItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> userId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> searchTitle = const Value.absent(),
                Value<String> searchContent = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<bool> isPinned = const Value.absent(),
                Value<bool> showInMenuBar = const Value.absent(),
                Value<bool> showArchivedInMenuBar = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<DateTime?> archivedAt = const Value.absent(),
                Value<int?> serverRevision = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion(
                id: id,
                userId: userId,
                title: title,
                content: content,
                searchTitle: searchTitle,
                searchContent: searchContent,
                icon: icon,
                isPinned: isPinned,
                showInMenuBar: showInMenuBar,
                showArchivedInMenuBar: showArchivedInMenuBar,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                archivedAt: archivedAt,
                serverRevision: serverRevision,
                syncStatus: syncStatus,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> userId = const Value.absent(),
                required String title,
                required String content,
                Value<String> searchTitle = const Value.absent(),
                Value<String> searchContent = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<bool> isPinned = const Value.absent(),
                Value<bool> showInMenuBar = const Value.absent(),
                Value<bool> showArchivedInMenuBar = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<DateTime?> archivedAt = const Value.absent(),
                Value<int?> serverRevision = const Value.absent(),
                required String syncStatus,
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion.insert(
                id: id,
                userId: userId,
                title: title,
                content: content,
                searchTitle: searchTitle,
                searchContent: searchContent,
                icon: icon,
                isPinned: isPinned,
                showInMenuBar: showInMenuBar,
                showArchivedInMenuBar: showArchivedInMenuBar,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                archivedAt: archivedAt,
                serverRevision: serverRevision,
                syncStatus: syncStatus,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ItemsTable,
      Item,
      $$ItemsTableFilterComposer,
      $$ItemsTableOrderingComposer,
      $$ItemsTableAnnotationComposer,
      $$ItemsTableCreateCompanionBuilder,
      $$ItemsTableUpdateCompanionBuilder,
      (Item, BaseReferences<_$AppDatabase, $ItemsTable, Item>),
      Item,
      PrefetchHooks Function()
    >;
typedef $$ItemSyncCheckpointsTableCreateCompanionBuilder =
    ItemSyncCheckpointsCompanion Function({
      required String userId,
      required int cursor,
      Value<int> rowid,
    });
typedef $$ItemSyncCheckpointsTableUpdateCompanionBuilder =
    ItemSyncCheckpointsCompanion Function({
      Value<String> userId,
      Value<int> cursor,
      Value<int> rowid,
    });

class $$ItemSyncCheckpointsTableFilterComposer
    extends Composer<_$AppDatabase, $ItemSyncCheckpointsTable> {
  $$ItemSyncCheckpointsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemSyncCheckpointsTableOrderingComposer
    extends Composer<_$AppDatabase, $ItemSyncCheckpointsTable> {
  $$ItemSyncCheckpointsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemSyncCheckpointsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ItemSyncCheckpointsTable> {
  $$ItemSyncCheckpointsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<int> get cursor =>
      $composableBuilder(column: $table.cursor, builder: (column) => column);
}

class $$ItemSyncCheckpointsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ItemSyncCheckpointsTable,
          ItemSyncCheckpoint,
          $$ItemSyncCheckpointsTableFilterComposer,
          $$ItemSyncCheckpointsTableOrderingComposer,
          $$ItemSyncCheckpointsTableAnnotationComposer,
          $$ItemSyncCheckpointsTableCreateCompanionBuilder,
          $$ItemSyncCheckpointsTableUpdateCompanionBuilder,
          (
            ItemSyncCheckpoint,
            BaseReferences<
              _$AppDatabase,
              $ItemSyncCheckpointsTable,
              ItemSyncCheckpoint
            >,
          ),
          ItemSyncCheckpoint,
          PrefetchHooks Function()
        > {
  $$ItemSyncCheckpointsTableTableManager(
    _$AppDatabase db,
    $ItemSyncCheckpointsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemSyncCheckpointsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemSyncCheckpointsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ItemSyncCheckpointsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemSyncCheckpointsCompanion(
                userId: userId,
                cursor: cursor,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String userId,
                required int cursor,
                Value<int> rowid = const Value.absent(),
              }) => ItemSyncCheckpointsCompanion.insert(
                userId: userId,
                cursor: cursor,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ItemSyncCheckpointsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ItemSyncCheckpointsTable,
      ItemSyncCheckpoint,
      $$ItemSyncCheckpointsTableFilterComposer,
      $$ItemSyncCheckpointsTableOrderingComposer,
      $$ItemSyncCheckpointsTableAnnotationComposer,
      $$ItemSyncCheckpointsTableCreateCompanionBuilder,
      $$ItemSyncCheckpointsTableUpdateCompanionBuilder,
      (
        ItemSyncCheckpoint,
        BaseReferences<
          _$AppDatabase,
          $ItemSyncCheckpointsTable,
          ItemSyncCheckpoint
        >,
      ),
      ItemSyncCheckpoint,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ItemsTableTableManager get items =>
      $$ItemsTableTableManager(_db, _db.items);
  $$ItemSyncCheckpointsTableTableManager get itemSyncCheckpoints =>
      $$ItemSyncCheckpointsTableTableManager(_db, _db.itemSyncCheckpoints);
}
