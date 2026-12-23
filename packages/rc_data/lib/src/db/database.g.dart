// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class MessageFts extends Table
    with
        TableInfo<MessageFts, MessageFt>,
        VirtualTableInfo<MessageFts, MessageFt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  MessageFts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [body];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_fts';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessageFt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  MessageFt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageFt(
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
    );
  }

  @override
  MessageFts createAlias(String alias) {
    return MessageFts(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
  @override
  String get moduleAndArgs =>
      'fts5(body, tokenize = \'trigram\', content = \'\')';
}

class MessageFt extends DataClass implements Insertable<MessageFt> {
  final String body;
  const MessageFt({required this.body});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['body'] = Variable<String>(body);
    return map;
  }

  MessageFtsCompanion toCompanion(bool nullToAbsent) {
    return MessageFtsCompanion(body: Value(body));
  }

  factory MessageFt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageFt(body: serializer.fromJson<String>(json['body']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'body': serializer.toJson<String>(body)};
  }

  MessageFt copyWith({String? body}) => MessageFt(body: body ?? this.body);
  MessageFt copyWithCompanion(MessageFtsCompanion data) {
    return MessageFt(body: data.body.present ? data.body.value : this.body);
  }

  @override
  String toString() {
    return (StringBuffer('MessageFt(')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => body.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MessageFt && other.body == this.body);
}

class MessageFtsCompanion extends UpdateCompanion<MessageFt> {
  final Value<String> body;
  final Value<int> rowid;
  const MessageFtsCompanion({
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessageFtsCompanion.insert({
    required String body,
    this.rowid = const Value.absent(),
  }) : body = Value(body);
  static Insertable<MessageFt> custom({
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessageFtsCompanion copyWith({Value<String>? body, Value<int>? rowid}) {
    return MessageFtsCompanion(
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessageFtsCompanion(')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SearchDocsTable extends SearchDocs
    with TableInfo<$SearchDocsTable, SearchDocRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SearchDocsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _docidMeta = const VerificationMeta('docid');
  @override
  late final GeneratedColumn<int> docid = GeneratedColumn<int>(
    'docid',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ridMeta = const VerificationMeta('rid');
  @override
  late final GeneratedColumn<String> rid = GeneratedColumn<String>(
    'rid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authorIdMeta = const VerificationMeta(
    'authorId',
  );
  @override
  late final GeneratedColumn<String> authorId = GeneratedColumn<String>(
    'author_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _flagsMeta = const VerificationMeta('flags');
  @override
  late final GeneratedColumn<int> flags = GeneratedColumn<int>(
    'flags',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    docid,
    messageId,
    rid,
    authorId,
    flags,
    body,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'search_docs';
  @override
  VerificationContext validateIntegrity(
    Insertable<SearchDocRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('docid')) {
      context.handle(
        _docidMeta,
        docid.isAcceptableOrUnknown(data['docid']!, _docidMeta),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('rid')) {
      context.handle(
        _ridMeta,
        rid.isAcceptableOrUnknown(data['rid']!, _ridMeta),
      );
    } else if (isInserting) {
      context.missing(_ridMeta);
    }
    if (data.containsKey('author_id')) {
      context.handle(
        _authorIdMeta,
        authorId.isAcceptableOrUnknown(data['author_id']!, _authorIdMeta),
      );
    } else if (isInserting) {
      context.missing(_authorIdMeta);
    }
    if (data.containsKey('flags')) {
      context.handle(
        _flagsMeta,
        flags.isAcceptableOrUnknown(data['flags']!, _flagsMeta),
      );
    } else if (isInserting) {
      context.missing(_flagsMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {docid};
  @override
  SearchDocRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SearchDocRow(
      docid: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}docid'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      rid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rid'],
      )!,
      authorId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author_id'],
      )!,
      flags: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}flags'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
    );
  }

  @override
  $SearchDocsTable createAlias(String alias) {
    return $SearchDocsTable(attachedDatabase, alias);
  }
}

class SearchDocRow extends DataClass implements Insertable<SearchDocRow> {
  final int docid;
  final String messageId;
  final String rid;
  final String authorId;

  /// Bity: 1 plik, 2 link, 4 przypięta.
  final int flags;

  /// Tekst, autor, nazwy plików i opisy załączników po ujednoliceniu (małe litery, bez
  /// ogonków). Treść odszyfrowanych wiadomości E2EE jest tu jawna, jak w `messages`.
  final String body;
  const SearchDocRow({
    required this.docid,
    required this.messageId,
    required this.rid,
    required this.authorId,
    required this.flags,
    required this.body,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['docid'] = Variable<int>(docid);
    map['message_id'] = Variable<String>(messageId);
    map['rid'] = Variable<String>(rid);
    map['author_id'] = Variable<String>(authorId);
    map['flags'] = Variable<int>(flags);
    map['body'] = Variable<String>(body);
    return map;
  }

  SearchDocsCompanion toCompanion(bool nullToAbsent) {
    return SearchDocsCompanion(
      docid: Value(docid),
      messageId: Value(messageId),
      rid: Value(rid),
      authorId: Value(authorId),
      flags: Value(flags),
      body: Value(body),
    );
  }

  factory SearchDocRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SearchDocRow(
      docid: serializer.fromJson<int>(json['docid']),
      messageId: serializer.fromJson<String>(json['messageId']),
      rid: serializer.fromJson<String>(json['rid']),
      authorId: serializer.fromJson<String>(json['authorId']),
      flags: serializer.fromJson<int>(json['flags']),
      body: serializer.fromJson<String>(json['body']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'docid': serializer.toJson<int>(docid),
      'messageId': serializer.toJson<String>(messageId),
      'rid': serializer.toJson<String>(rid),
      'authorId': serializer.toJson<String>(authorId),
      'flags': serializer.toJson<int>(flags),
      'body': serializer.toJson<String>(body),
    };
  }

  SearchDocRow copyWith({
    int? docid,
    String? messageId,
    String? rid,
    String? authorId,
    int? flags,
    String? body,
  }) => SearchDocRow(
    docid: docid ?? this.docid,
    messageId: messageId ?? this.messageId,
    rid: rid ?? this.rid,
    authorId: authorId ?? this.authorId,
    flags: flags ?? this.flags,
    body: body ?? this.body,
  );
  SearchDocRow copyWithCompanion(SearchDocsCompanion data) {
    return SearchDocRow(
      docid: data.docid.present ? data.docid.value : this.docid,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      rid: data.rid.present ? data.rid.value : this.rid,
      authorId: data.authorId.present ? data.authorId.value : this.authorId,
      flags: data.flags.present ? data.flags.value : this.flags,
      body: data.body.present ? data.body.value : this.body,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SearchDocRow(')
          ..write('docid: $docid, ')
          ..write('messageId: $messageId, ')
          ..write('rid: $rid, ')
          ..write('authorId: $authorId, ')
          ..write('flags: $flags, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(docid, messageId, rid, authorId, flags, body);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SearchDocRow &&
          other.docid == this.docid &&
          other.messageId == this.messageId &&
          other.rid == this.rid &&
          other.authorId == this.authorId &&
          other.flags == this.flags &&
          other.body == this.body);
}

class SearchDocsCompanion extends UpdateCompanion<SearchDocRow> {
  final Value<int> docid;
  final Value<String> messageId;
  final Value<String> rid;
  final Value<String> authorId;
  final Value<int> flags;
  final Value<String> body;
  const SearchDocsCompanion({
    this.docid = const Value.absent(),
    this.messageId = const Value.absent(),
    this.rid = const Value.absent(),
    this.authorId = const Value.absent(),
    this.flags = const Value.absent(),
    this.body = const Value.absent(),
  });
  SearchDocsCompanion.insert({
    this.docid = const Value.absent(),
    required String messageId,
    required String rid,
    required String authorId,
    required int flags,
    required String body,
  }) : messageId = Value(messageId),
       rid = Value(rid),
       authorId = Value(authorId),
       flags = Value(flags),
       body = Value(body);
  static Insertable<SearchDocRow> custom({
    Expression<int>? docid,
    Expression<String>? messageId,
    Expression<String>? rid,
    Expression<String>? authorId,
    Expression<int>? flags,
    Expression<String>? body,
  }) {
    return RawValuesInsertable({
      if (docid != null) 'docid': docid,
      if (messageId != null) 'message_id': messageId,
      if (rid != null) 'rid': rid,
      if (authorId != null) 'author_id': authorId,
      if (flags != null) 'flags': flags,
      if (body != null) 'body': body,
    });
  }

  SearchDocsCompanion copyWith({
    Value<int>? docid,
    Value<String>? messageId,
    Value<String>? rid,
    Value<String>? authorId,
    Value<int>? flags,
    Value<String>? body,
  }) {
    return SearchDocsCompanion(
      docid: docid ?? this.docid,
      messageId: messageId ?? this.messageId,
      rid: rid ?? this.rid,
      authorId: authorId ?? this.authorId,
      flags: flags ?? this.flags,
      body: body ?? this.body,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (docid.present) {
      map['docid'] = Variable<int>(docid.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (rid.present) {
      map['rid'] = Variable<String>(rid.value);
    }
    if (authorId.present) {
      map['author_id'] = Variable<String>(authorId.value);
    }
    if (flags.present) {
      map['flags'] = Variable<int>(flags.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SearchDocsCompanion(')
          ..write('docid: $docid, ')
          ..write('messageId: $messageId, ')
          ..write('rid: $rid, ')
          ..write('authorId: $authorId, ')
          ..write('flags: $flags, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }
}

class $MessagesTable extends Messages
    with TableInfo<$MessagesTable, MessageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ridMeta = const VerificationMeta('rid');
  @override
  late final GeneratedColumn<String> rid = GeneratedColumn<String>(
    'rid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _threadIdMeta = const VerificationMeta(
    'threadId',
  );
  @override
  late final GeneratedColumn<String> threadId = GeneratedColumn<String>(
    'thread_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _showInChannelMeta = const VerificationMeta(
    'showInChannel',
  );
  @override
  late final GeneratedColumn<bool> showInChannel = GeneratedColumn<bool>(
    'show_in_channel',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_in_channel" IN (0, 1))',
    ),
  );
  static const VerificationMeta _deliveryMeta = const VerificationMeta(
    'delivery',
  );
  @override
  late final GeneratedColumn<int> delivery = GeneratedColumn<int>(
    'delivery',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _e2eMeta = const VerificationMeta('e2e');
  @override
  late final GeneratedColumn<int> e2e = GeneratedColumn<int>(
    'e2e',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sendBlockMeta = const VerificationMeta(
    'sendBlock',
  );
  @override
  late final GeneratedColumn<int> sendBlock = GeneratedColumn<int>(
    'send_block',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<int> archivedAt = GeneratedColumn<int>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    rid,
    ts,
    updatedAt,
    threadId,
    showInChannel,
    delivery,
    json,
    e2e,
    sendBlock,
    archivedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('rid')) {
      context.handle(
        _ridMeta,
        rid.isAcceptableOrUnknown(data['rid']!, _ridMeta),
      );
    } else if (isInserting) {
      context.missing(_ridMeta);
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('thread_id')) {
      context.handle(
        _threadIdMeta,
        threadId.isAcceptableOrUnknown(data['thread_id']!, _threadIdMeta),
      );
    }
    if (data.containsKey('show_in_channel')) {
      context.handle(
        _showInChannelMeta,
        showInChannel.isAcceptableOrUnknown(
          data['show_in_channel']!,
          _showInChannelMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_showInChannelMeta);
    }
    if (data.containsKey('delivery')) {
      context.handle(
        _deliveryMeta,
        delivery.isAcceptableOrUnknown(data['delivery']!, _deliveryMeta),
      );
    } else if (isInserting) {
      context.missing(_deliveryMeta);
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('e2e')) {
      context.handle(
        _e2eMeta,
        e2e.isAcceptableOrUnknown(data['e2e']!, _e2eMeta),
      );
    }
    if (data.containsKey('send_block')) {
      context.handle(
        _sendBlockMeta,
        sendBlock.isAcceptableOrUnknown(data['send_block']!, _sendBlockMeta),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MessageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      rid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rid'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
      threadId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thread_id'],
      ),
      showInChannel: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_in_channel'],
      )!,
      delivery: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delivery'],
      )!,
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
      e2e: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}e2e'],
      ),
      sendBlock: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}send_block'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archived_at'],
      ),
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class MessageRow extends DataClass implements Insertable<MessageRow> {
  final String id;
  final String rid;
  final int ts;
  final int? updatedAt;
  final String? threadId;
  final bool showInChannel;

  /// Indeks `DeliveryStatus`: 0 wysłana, 1 wysyłana, 2 nieudana, 3 czeka na sieć.
  final int delivery;

  /// Cała `Message` jako JSON (bez `delivery`, `e2e` i `sendBlock`, które są kolumnami). Treść
  /// odszyfrowanej wiadomości E2EE jest tu jawna, jak każdej zwykłej wiadomości.
  final String json;

  /// Indeks `E2eMessageState`; null dla zwykłej wiadomości. Nieodszyfrowana zostaje tu z
  /// szyfrogramem (`content` w JSON-ie) do ponowienia po otrzymaniu klucza.
  final int? e2e;

  /// Indeks `E2eSendBlockReason` wiadomości, której nie da się wysłać zaszyfrowanej.
  final int? sendBlock;

  /// Czas usunięcia z serwera wiadomości zachowanej przez lokalne archiwum (usunięta po
  /// terminie przechowywania); null dla wiadomości, która jest na serwerze.
  final int? archivedAt;
  const MessageRow({
    required this.id,
    required this.rid,
    required this.ts,
    this.updatedAt,
    this.threadId,
    required this.showInChannel,
    required this.delivery,
    required this.json,
    this.e2e,
    this.sendBlock,
    this.archivedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['rid'] = Variable<String>(rid);
    map['ts'] = Variable<int>(ts);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    if (!nullToAbsent || threadId != null) {
      map['thread_id'] = Variable<String>(threadId);
    }
    map['show_in_channel'] = Variable<bool>(showInChannel);
    map['delivery'] = Variable<int>(delivery);
    map['json'] = Variable<String>(json);
    if (!nullToAbsent || e2e != null) {
      map['e2e'] = Variable<int>(e2e);
    }
    if (!nullToAbsent || sendBlock != null) {
      map['send_block'] = Variable<int>(sendBlock);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<int>(archivedAt);
    }
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      id: Value(id),
      rid: Value(rid),
      ts: Value(ts),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      threadId: threadId == null && nullToAbsent
          ? const Value.absent()
          : Value(threadId),
      showInChannel: Value(showInChannel),
      delivery: Value(delivery),
      json: Value(json),
      e2e: e2e == null && nullToAbsent ? const Value.absent() : Value(e2e),
      sendBlock: sendBlock == null && nullToAbsent
          ? const Value.absent()
          : Value(sendBlock),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
    );
  }

  factory MessageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageRow(
      id: serializer.fromJson<String>(json['id']),
      rid: serializer.fromJson<String>(json['rid']),
      ts: serializer.fromJson<int>(json['ts']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
      threadId: serializer.fromJson<String?>(json['threadId']),
      showInChannel: serializer.fromJson<bool>(json['showInChannel']),
      delivery: serializer.fromJson<int>(json['delivery']),
      json: serializer.fromJson<String>(json['json']),
      e2e: serializer.fromJson<int?>(json['e2e']),
      sendBlock: serializer.fromJson<int?>(json['sendBlock']),
      archivedAt: serializer.fromJson<int?>(json['archivedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'rid': serializer.toJson<String>(rid),
      'ts': serializer.toJson<int>(ts),
      'updatedAt': serializer.toJson<int?>(updatedAt),
      'threadId': serializer.toJson<String?>(threadId),
      'showInChannel': serializer.toJson<bool>(showInChannel),
      'delivery': serializer.toJson<int>(delivery),
      'json': serializer.toJson<String>(json),
      'e2e': serializer.toJson<int?>(e2e),
      'sendBlock': serializer.toJson<int?>(sendBlock),
      'archivedAt': serializer.toJson<int?>(archivedAt),
    };
  }

  MessageRow copyWith({
    String? id,
    String? rid,
    int? ts,
    Value<int?> updatedAt = const Value.absent(),
    Value<String?> threadId = const Value.absent(),
    bool? showInChannel,
    int? delivery,
    String? json,
    Value<int?> e2e = const Value.absent(),
    Value<int?> sendBlock = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
  }) => MessageRow(
    id: id ?? this.id,
    rid: rid ?? this.rid,
    ts: ts ?? this.ts,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    threadId: threadId.present ? threadId.value : this.threadId,
    showInChannel: showInChannel ?? this.showInChannel,
    delivery: delivery ?? this.delivery,
    json: json ?? this.json,
    e2e: e2e.present ? e2e.value : this.e2e,
    sendBlock: sendBlock.present ? sendBlock.value : this.sendBlock,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
  );
  MessageRow copyWithCompanion(MessagesCompanion data) {
    return MessageRow(
      id: data.id.present ? data.id.value : this.id,
      rid: data.rid.present ? data.rid.value : this.rid,
      ts: data.ts.present ? data.ts.value : this.ts,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      threadId: data.threadId.present ? data.threadId.value : this.threadId,
      showInChannel: data.showInChannel.present
          ? data.showInChannel.value
          : this.showInChannel,
      delivery: data.delivery.present ? data.delivery.value : this.delivery,
      json: data.json.present ? data.json.value : this.json,
      e2e: data.e2e.present ? data.e2e.value : this.e2e,
      sendBlock: data.sendBlock.present ? data.sendBlock.value : this.sendBlock,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessageRow(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('ts: $ts, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('threadId: $threadId, ')
          ..write('showInChannel: $showInChannel, ')
          ..write('delivery: $delivery, ')
          ..write('json: $json, ')
          ..write('e2e: $e2e, ')
          ..write('sendBlock: $sendBlock, ')
          ..write('archivedAt: $archivedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    rid,
    ts,
    updatedAt,
    threadId,
    showInChannel,
    delivery,
    json,
    e2e,
    sendBlock,
    archivedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageRow &&
          other.id == this.id &&
          other.rid == this.rid &&
          other.ts == this.ts &&
          other.updatedAt == this.updatedAt &&
          other.threadId == this.threadId &&
          other.showInChannel == this.showInChannel &&
          other.delivery == this.delivery &&
          other.json == this.json &&
          other.e2e == this.e2e &&
          other.sendBlock == this.sendBlock &&
          other.archivedAt == this.archivedAt);
}

class MessagesCompanion extends UpdateCompanion<MessageRow> {
  final Value<String> id;
  final Value<String> rid;
  final Value<int> ts;
  final Value<int?> updatedAt;
  final Value<String?> threadId;
  final Value<bool> showInChannel;
  final Value<int> delivery;
  final Value<String> json;
  final Value<int?> e2e;
  final Value<int?> sendBlock;
  final Value<int?> archivedAt;
  final Value<int> rowid;
  const MessagesCompanion({
    this.id = const Value.absent(),
    this.rid = const Value.absent(),
    this.ts = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.threadId = const Value.absent(),
    this.showInChannel = const Value.absent(),
    this.delivery = const Value.absent(),
    this.json = const Value.absent(),
    this.e2e = const Value.absent(),
    this.sendBlock = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessagesCompanion.insert({
    required String id,
    required String rid,
    required int ts,
    this.updatedAt = const Value.absent(),
    this.threadId = const Value.absent(),
    required bool showInChannel,
    required int delivery,
    required String json,
    this.e2e = const Value.absent(),
    this.sendBlock = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       rid = Value(rid),
       ts = Value(ts),
       showInChannel = Value(showInChannel),
       delivery = Value(delivery),
       json = Value(json);
  static Insertable<MessageRow> custom({
    Expression<String>? id,
    Expression<String>? rid,
    Expression<int>? ts,
    Expression<int>? updatedAt,
    Expression<String>? threadId,
    Expression<bool>? showInChannel,
    Expression<int>? delivery,
    Expression<String>? json,
    Expression<int>? e2e,
    Expression<int>? sendBlock,
    Expression<int>? archivedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (rid != null) 'rid': rid,
      if (ts != null) 'ts': ts,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (threadId != null) 'thread_id': threadId,
      if (showInChannel != null) 'show_in_channel': showInChannel,
      if (delivery != null) 'delivery': delivery,
      if (json != null) 'json': json,
      if (e2e != null) 'e2e': e2e,
      if (sendBlock != null) 'send_block': sendBlock,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? rid,
    Value<int>? ts,
    Value<int?>? updatedAt,
    Value<String?>? threadId,
    Value<bool>? showInChannel,
    Value<int>? delivery,
    Value<String>? json,
    Value<int?>? e2e,
    Value<int?>? sendBlock,
    Value<int?>? archivedAt,
    Value<int>? rowid,
  }) {
    return MessagesCompanion(
      id: id ?? this.id,
      rid: rid ?? this.rid,
      ts: ts ?? this.ts,
      updatedAt: updatedAt ?? this.updatedAt,
      threadId: threadId ?? this.threadId,
      showInChannel: showInChannel ?? this.showInChannel,
      delivery: delivery ?? this.delivery,
      json: json ?? this.json,
      e2e: e2e ?? this.e2e,
      sendBlock: sendBlock ?? this.sendBlock,
      archivedAt: archivedAt ?? this.archivedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (rid.present) {
      map['rid'] = Variable<String>(rid.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (threadId.present) {
      map['thread_id'] = Variable<String>(threadId.value);
    }
    if (showInChannel.present) {
      map['show_in_channel'] = Variable<bool>(showInChannel.value);
    }
    if (delivery.present) {
      map['delivery'] = Variable<int>(delivery.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (e2e.present) {
      map['e2e'] = Variable<int>(e2e.value);
    }
    if (sendBlock.present) {
      map['send_block'] = Variable<int>(sendBlock.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<int>(archivedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('ts: $ts, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('threadId: $threadId, ')
          ..write('showInChannel: $showInChannel, ')
          ..write('delivery: $delivery, ')
          ..write('json: $json, ')
          ..write('e2e: $e2e, ')
          ..write('sendBlock: $sendBlock, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RoomsTable extends Rooms with TableInfo<$RoomsTable, RoomRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoomsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastMessageAtMeta = const VerificationMeta(
    'lastMessageAt',
  );
  @override
  late final GeneratedColumn<int> lastMessageAt = GeneratedColumn<int>(
    'last_message_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastMessageE2eMeta = const VerificationMeta(
    'lastMessageE2e',
  );
  @override
  late final GeneratedColumn<int> lastMessageE2e = GeneratedColumn<int>(
    'last_message_e2e',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    updatedAt,
    lastMessageAt,
    json,
    lastMessageE2e,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rooms';
  @override
  VerificationContext validateIntegrity(
    Insertable<RoomRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('last_message_at')) {
      context.handle(
        _lastMessageAtMeta,
        lastMessageAt.isAcceptableOrUnknown(
          data['last_message_at']!,
          _lastMessageAtMeta,
        ),
      );
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('last_message_e2e')) {
      context.handle(
        _lastMessageE2eMeta,
        lastMessageE2e.isAcceptableOrUnknown(
          data['last_message_e2e']!,
          _lastMessageE2eMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RoomRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoomRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
      lastMessageAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_message_at'],
      ),
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
      lastMessageE2e: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_message_e2e'],
      ),
    );
  }

  @override
  $RoomsTable createAlias(String alias) {
    return $RoomsTable(attachedDatabase, alias);
  }
}

class RoomRow extends DataClass implements Insertable<RoomRow> {
  final String id;
  final int? updatedAt;
  final int? lastMessageAt;

  /// Cały `Room` jako JSON.
  final String json;

  /// Indeks `E2eMessageState` ostatniej wiadomości pokoju (`lastMessage`); null, gdy nie jest
  /// szyfrowana. Stan zna tylko klient, więc nie ma go w JSON-ie.
  final int? lastMessageE2e;
  const RoomRow({
    required this.id,
    this.updatedAt,
    this.lastMessageAt,
    required this.json,
    this.lastMessageE2e,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    if (!nullToAbsent || lastMessageAt != null) {
      map['last_message_at'] = Variable<int>(lastMessageAt);
    }
    map['json'] = Variable<String>(json);
    if (!nullToAbsent || lastMessageE2e != null) {
      map['last_message_e2e'] = Variable<int>(lastMessageE2e);
    }
    return map;
  }

  RoomsCompanion toCompanion(bool nullToAbsent) {
    return RoomsCompanion(
      id: Value(id),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      lastMessageAt: lastMessageAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastMessageAt),
      json: Value(json),
      lastMessageE2e: lastMessageE2e == null && nullToAbsent
          ? const Value.absent()
          : Value(lastMessageE2e),
    );
  }

  factory RoomRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoomRow(
      id: serializer.fromJson<String>(json['id']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
      lastMessageAt: serializer.fromJson<int?>(json['lastMessageAt']),
      json: serializer.fromJson<String>(json['json']),
      lastMessageE2e: serializer.fromJson<int?>(json['lastMessageE2e']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'updatedAt': serializer.toJson<int?>(updatedAt),
      'lastMessageAt': serializer.toJson<int?>(lastMessageAt),
      'json': serializer.toJson<String>(json),
      'lastMessageE2e': serializer.toJson<int?>(lastMessageE2e),
    };
  }

  RoomRow copyWith({
    String? id,
    Value<int?> updatedAt = const Value.absent(),
    Value<int?> lastMessageAt = const Value.absent(),
    String? json,
    Value<int?> lastMessageE2e = const Value.absent(),
  }) => RoomRow(
    id: id ?? this.id,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    lastMessageAt: lastMessageAt.present
        ? lastMessageAt.value
        : this.lastMessageAt,
    json: json ?? this.json,
    lastMessageE2e: lastMessageE2e.present
        ? lastMessageE2e.value
        : this.lastMessageE2e,
  );
  RoomRow copyWithCompanion(RoomsCompanion data) {
    return RoomRow(
      id: data.id.present ? data.id.value : this.id,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      lastMessageAt: data.lastMessageAt.present
          ? data.lastMessageAt.value
          : this.lastMessageAt,
      json: data.json.present ? data.json.value : this.json,
      lastMessageE2e: data.lastMessageE2e.present
          ? data.lastMessageE2e.value
          : this.lastMessageE2e,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoomRow(')
          ..write('id: $id, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastMessageAt: $lastMessageAt, ')
          ..write('json: $json, ')
          ..write('lastMessageE2e: $lastMessageE2e')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, updatedAt, lastMessageAt, json, lastMessageE2e);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoomRow &&
          other.id == this.id &&
          other.updatedAt == this.updatedAt &&
          other.lastMessageAt == this.lastMessageAt &&
          other.json == this.json &&
          other.lastMessageE2e == this.lastMessageE2e);
}

class RoomsCompanion extends UpdateCompanion<RoomRow> {
  final Value<String> id;
  final Value<int?> updatedAt;
  final Value<int?> lastMessageAt;
  final Value<String> json;
  final Value<int?> lastMessageE2e;
  final Value<int> rowid;
  const RoomsCompanion({
    this.id = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.lastMessageAt = const Value.absent(),
    this.json = const Value.absent(),
    this.lastMessageE2e = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoomsCompanion.insert({
    required String id,
    this.updatedAt = const Value.absent(),
    this.lastMessageAt = const Value.absent(),
    required String json,
    this.lastMessageE2e = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       json = Value(json);
  static Insertable<RoomRow> custom({
    Expression<String>? id,
    Expression<int>? updatedAt,
    Expression<int>? lastMessageAt,
    Expression<String>? json,
    Expression<int>? lastMessageE2e,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (lastMessageAt != null) 'last_message_at': lastMessageAt,
      if (json != null) 'json': json,
      if (lastMessageE2e != null) 'last_message_e2e': lastMessageE2e,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoomsCompanion copyWith({
    Value<String>? id,
    Value<int?>? updatedAt,
    Value<int?>? lastMessageAt,
    Value<String>? json,
    Value<int?>? lastMessageE2e,
    Value<int>? rowid,
  }) {
    return RoomsCompanion(
      id: id ?? this.id,
      updatedAt: updatedAt ?? this.updatedAt,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      json: json ?? this.json,
      lastMessageE2e: lastMessageE2e ?? this.lastMessageE2e,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (lastMessageAt.present) {
      map['last_message_at'] = Variable<int>(lastMessageAt.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (lastMessageE2e.present) {
      map['last_message_e2e'] = Variable<int>(lastMessageE2e.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoomsCompanion(')
          ..write('id: $id, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('lastMessageAt: $lastMessageAt, ')
          ..write('json: $json, ')
          ..write('lastMessageE2e: $lastMessageE2e, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SubscriptionsTable extends Subscriptions
    with TableInfo<$SubscriptionsTable, SubscriptionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SubscriptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ridMeta = const VerificationMeta('rid');
  @override
  late final GeneratedColumn<String> rid = GeneratedColumn<String>(
    'rid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _openMeta = const VerificationMeta('open');
  @override
  late final GeneratedColumn<bool> open = GeneratedColumn<bool>(
    'open',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("open" IN (0, 1))',
    ),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    rid,
    open,
    favorite,
    updatedAt,
    json,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'subscriptions';
  @override
  VerificationContext validateIntegrity(
    Insertable<SubscriptionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('rid')) {
      context.handle(
        _ridMeta,
        rid.isAcceptableOrUnknown(data['rid']!, _ridMeta),
      );
    } else if (isInserting) {
      context.missing(_ridMeta);
    }
    if (data.containsKey('open')) {
      context.handle(
        _openMeta,
        open.isAcceptableOrUnknown(data['open']!, _openMeta),
      );
    } else if (isInserting) {
      context.missing(_openMeta);
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    } else if (isInserting) {
      context.missing(_favoriteMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SubscriptionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SubscriptionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      rid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rid'],
      )!,
      open: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}open'],
      )!,
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
    );
  }

  @override
  $SubscriptionsTable createAlias(String alias) {
    return $SubscriptionsTable(attachedDatabase, alias);
  }
}

class SubscriptionRow extends DataClass implements Insertable<SubscriptionRow> {
  final String id;
  final String rid;
  final bool open;
  final bool favorite;
  final int? updatedAt;

  /// Cała `Subscription` jako JSON.
  final String json;
  const SubscriptionRow({
    required this.id,
    required this.rid,
    required this.open,
    required this.favorite,
    this.updatedAt,
    required this.json,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['rid'] = Variable<String>(rid);
    map['open'] = Variable<bool>(open);
    map['favorite'] = Variable<bool>(favorite);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    map['json'] = Variable<String>(json);
    return map;
  }

  SubscriptionsCompanion toCompanion(bool nullToAbsent) {
    return SubscriptionsCompanion(
      id: Value(id),
      rid: Value(rid),
      open: Value(open),
      favorite: Value(favorite),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      json: Value(json),
    );
  }

  factory SubscriptionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SubscriptionRow(
      id: serializer.fromJson<String>(json['id']),
      rid: serializer.fromJson<String>(json['rid']),
      open: serializer.fromJson<bool>(json['open']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
      json: serializer.fromJson<String>(json['json']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'rid': serializer.toJson<String>(rid),
      'open': serializer.toJson<bool>(open),
      'favorite': serializer.toJson<bool>(favorite),
      'updatedAt': serializer.toJson<int?>(updatedAt),
      'json': serializer.toJson<String>(json),
    };
  }

  SubscriptionRow copyWith({
    String? id,
    String? rid,
    bool? open,
    bool? favorite,
    Value<int?> updatedAt = const Value.absent(),
    String? json,
  }) => SubscriptionRow(
    id: id ?? this.id,
    rid: rid ?? this.rid,
    open: open ?? this.open,
    favorite: favorite ?? this.favorite,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    json: json ?? this.json,
  );
  SubscriptionRow copyWithCompanion(SubscriptionsCompanion data) {
    return SubscriptionRow(
      id: data.id.present ? data.id.value : this.id,
      rid: data.rid.present ? data.rid.value : this.rid,
      open: data.open.present ? data.open.value : this.open,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      json: data.json.present ? data.json.value : this.json,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SubscriptionRow(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('open: $open, ')
          ..write('favorite: $favorite, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('json: $json')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, rid, open, favorite, updatedAt, json);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SubscriptionRow &&
          other.id == this.id &&
          other.rid == this.rid &&
          other.open == this.open &&
          other.favorite == this.favorite &&
          other.updatedAt == this.updatedAt &&
          other.json == this.json);
}

class SubscriptionsCompanion extends UpdateCompanion<SubscriptionRow> {
  final Value<String> id;
  final Value<String> rid;
  final Value<bool> open;
  final Value<bool> favorite;
  final Value<int?> updatedAt;
  final Value<String> json;
  final Value<int> rowid;
  const SubscriptionsCompanion({
    this.id = const Value.absent(),
    this.rid = const Value.absent(),
    this.open = const Value.absent(),
    this.favorite = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.json = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SubscriptionsCompanion.insert({
    required String id,
    required String rid,
    required bool open,
    required bool favorite,
    this.updatedAt = const Value.absent(),
    required String json,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       rid = Value(rid),
       open = Value(open),
       favorite = Value(favorite),
       json = Value(json);
  static Insertable<SubscriptionRow> custom({
    Expression<String>? id,
    Expression<String>? rid,
    Expression<bool>? open,
    Expression<bool>? favorite,
    Expression<int>? updatedAt,
    Expression<String>? json,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (rid != null) 'rid': rid,
      if (open != null) 'open': open,
      if (favorite != null) 'favorite': favorite,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (json != null) 'json': json,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SubscriptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? rid,
    Value<bool>? open,
    Value<bool>? favorite,
    Value<int?>? updatedAt,
    Value<String>? json,
    Value<int>? rowid,
  }) {
    return SubscriptionsCompanion(
      id: id ?? this.id,
      rid: rid ?? this.rid,
      open: open ?? this.open,
      favorite: favorite ?? this.favorite,
      updatedAt: updatedAt ?? this.updatedAt,
      json: json ?? this.json,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (rid.present) {
      map['rid'] = Variable<String>(rid.value);
    }
    if (open.present) {
      map['open'] = Variable<bool>(open.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SubscriptionsCompanion(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('open: $open, ')
          ..write('favorite: $favorite, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('json: $json, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TombstonesTable extends Tombstones
    with TableInfo<$TombstonesTable, TombstoneRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TombstonesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ridMeta = const VerificationMeta('rid');
  @override
  late final GeneratedColumn<String> rid = GeneratedColumn<String>(
    'rid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, rid, deletedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tombstones';
  @override
  VerificationContext validateIntegrity(
    Insertable<TombstoneRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('rid')) {
      context.handle(
        _ridMeta,
        rid.isAcceptableOrUnknown(data['rid']!, _ridMeta),
      );
    } else if (isInserting) {
      context.missing(_ridMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TombstoneRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TombstoneRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      rid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rid'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $TombstonesTable createAlias(String alias) {
    return $TombstonesTable(attachedDatabase, alias);
  }
}

class TombstoneRow extends DataClass implements Insertable<TombstoneRow> {
  final String id;
  final String rid;

  /// Czas usunięcia z serwera; brak, gdy usunięcie przyszło zdarzeniem bez czasu.
  final int? deletedAt;
  const TombstoneRow({required this.id, required this.rid, this.deletedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['rid'] = Variable<String>(rid);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  TombstonesCompanion toCompanion(bool nullToAbsent) {
    return TombstonesCompanion(
      id: Value(id),
      rid: Value(rid),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory TombstoneRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TombstoneRow(
      id: serializer.fromJson<String>(json['id']),
      rid: serializer.fromJson<String>(json['rid']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'rid': serializer.toJson<String>(rid),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  TombstoneRow copyWith({
    String? id,
    String? rid,
    Value<int?> deletedAt = const Value.absent(),
  }) => TombstoneRow(
    id: id ?? this.id,
    rid: rid ?? this.rid,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  TombstoneRow copyWithCompanion(TombstonesCompanion data) {
    return TombstoneRow(
      id: data.id.present ? data.id.value : this.id,
      rid: data.rid.present ? data.rid.value : this.rid,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TombstoneRow(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, rid, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TombstoneRow &&
          other.id == this.id &&
          other.rid == this.rid &&
          other.deletedAt == this.deletedAt);
}

class TombstonesCompanion extends UpdateCompanion<TombstoneRow> {
  final Value<String> id;
  final Value<String> rid;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const TombstonesCompanion({
    this.id = const Value.absent(),
    this.rid = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TombstonesCompanion.insert({
    required String id,
    required String rid,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       rid = Value(rid);
  static Insertable<TombstoneRow> custom({
    Expression<String>? id,
    Expression<String>? rid,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (rid != null) 'rid': rid,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TombstonesCompanion copyWith({
    Value<String>? id,
    Value<String>? rid,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return TombstonesCompanion(
      id: id ?? this.id,
      rid: rid ?? this.rid,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (rid.present) {
      map['rid'] = Variable<String>(rid.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TombstonesCompanion(')
          ..write('id: $id, ')
          ..write('rid: $rid, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RoomSyncStatesTable extends RoomSyncStates
    with TableInfo<$RoomSyncStatesTable, RoomSyncRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoomSyncStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _ridMeta = const VerificationMeta('rid');
  @override
  late final GeneratedColumn<String> rid = GeneratedColumn<String>(
    'rid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedCursorMeta = const VerificationMeta(
    'updatedCursor',
  );
  @override
  late final GeneratedColumn<int> updatedCursor = GeneratedColumn<int>(
    'updated_cursor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedCursorMeta = const VerificationMeta(
    'deletedCursor',
  );
  @override
  late final GeneratedColumn<int> deletedCursor = GeneratedColumn<int>(
    'deleted_cursor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _olderCursorMeta = const VerificationMeta(
    'olderCursor',
  );
  @override
  late final GeneratedColumn<String> olderCursor = GeneratedColumn<String>(
    'older_cursor',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hasOlderMeta = const VerificationMeta(
    'hasOlder',
  );
  @override
  late final GeneratedColumn<bool> hasOlder = GeneratedColumn<bool>(
    'has_older',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_older" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    rid,
    updatedCursor,
    deletedCursor,
    olderCursor,
    hasOlder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'room_sync_states';
  @override
  VerificationContext validateIntegrity(
    Insertable<RoomSyncRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('rid')) {
      context.handle(
        _ridMeta,
        rid.isAcceptableOrUnknown(data['rid']!, _ridMeta),
      );
    } else if (isInserting) {
      context.missing(_ridMeta);
    }
    if (data.containsKey('updated_cursor')) {
      context.handle(
        _updatedCursorMeta,
        updatedCursor.isAcceptableOrUnknown(
          data['updated_cursor']!,
          _updatedCursorMeta,
        ),
      );
    }
    if (data.containsKey('deleted_cursor')) {
      context.handle(
        _deletedCursorMeta,
        deletedCursor.isAcceptableOrUnknown(
          data['deleted_cursor']!,
          _deletedCursorMeta,
        ),
      );
    }
    if (data.containsKey('older_cursor')) {
      context.handle(
        _olderCursorMeta,
        olderCursor.isAcceptableOrUnknown(
          data['older_cursor']!,
          _olderCursorMeta,
        ),
      );
    }
    if (data.containsKey('has_older')) {
      context.handle(
        _hasOlderMeta,
        hasOlder.isAcceptableOrUnknown(data['has_older']!, _hasOlderMeta),
      );
    } else if (isInserting) {
      context.missing(_hasOlderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {rid};
  @override
  RoomSyncRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoomSyncRow(
      rid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rid'],
      )!,
      updatedCursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_cursor'],
      ),
      deletedCursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_cursor'],
      ),
      olderCursor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}older_cursor'],
      ),
      hasOlder: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_older'],
      )!,
    );
  }

  @override
  $RoomSyncStatesTable createAlias(String alias) {
    return $RoomSyncStatesTable(attachedDatabase, alias);
  }
}

class RoomSyncRow extends DataClass implements Insertable<RoomSyncRow> {
  final String rid;

  /// Największy `_updatedAt` z pełnego przejścia `chat.syncMessages type=UPDATED`.
  final int? updatedCursor;

  /// Największy `_deletedAt` z pełnego przejścia `type=DELETED`.
  final int? deletedCursor;

  /// Kursor starszej strony historii z serwera.
  final String? olderCursor;

  /// Fałsz, gdy pobrano już początek historii.
  final bool hasOlder;
  const RoomSyncRow({
    required this.rid,
    this.updatedCursor,
    this.deletedCursor,
    this.olderCursor,
    required this.hasOlder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['rid'] = Variable<String>(rid);
    if (!nullToAbsent || updatedCursor != null) {
      map['updated_cursor'] = Variable<int>(updatedCursor);
    }
    if (!nullToAbsent || deletedCursor != null) {
      map['deleted_cursor'] = Variable<int>(deletedCursor);
    }
    if (!nullToAbsent || olderCursor != null) {
      map['older_cursor'] = Variable<String>(olderCursor);
    }
    map['has_older'] = Variable<bool>(hasOlder);
    return map;
  }

  RoomSyncStatesCompanion toCompanion(bool nullToAbsent) {
    return RoomSyncStatesCompanion(
      rid: Value(rid),
      updatedCursor: updatedCursor == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedCursor),
      deletedCursor: deletedCursor == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedCursor),
      olderCursor: olderCursor == null && nullToAbsent
          ? const Value.absent()
          : Value(olderCursor),
      hasOlder: Value(hasOlder),
    );
  }

  factory RoomSyncRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoomSyncRow(
      rid: serializer.fromJson<String>(json['rid']),
      updatedCursor: serializer.fromJson<int?>(json['updatedCursor']),
      deletedCursor: serializer.fromJson<int?>(json['deletedCursor']),
      olderCursor: serializer.fromJson<String?>(json['olderCursor']),
      hasOlder: serializer.fromJson<bool>(json['hasOlder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'rid': serializer.toJson<String>(rid),
      'updatedCursor': serializer.toJson<int?>(updatedCursor),
      'deletedCursor': serializer.toJson<int?>(deletedCursor),
      'olderCursor': serializer.toJson<String?>(olderCursor),
      'hasOlder': serializer.toJson<bool>(hasOlder),
    };
  }

  RoomSyncRow copyWith({
    String? rid,
    Value<int?> updatedCursor = const Value.absent(),
    Value<int?> deletedCursor = const Value.absent(),
    Value<String?> olderCursor = const Value.absent(),
    bool? hasOlder,
  }) => RoomSyncRow(
    rid: rid ?? this.rid,
    updatedCursor: updatedCursor.present
        ? updatedCursor.value
        : this.updatedCursor,
    deletedCursor: deletedCursor.present
        ? deletedCursor.value
        : this.deletedCursor,
    olderCursor: olderCursor.present ? olderCursor.value : this.olderCursor,
    hasOlder: hasOlder ?? this.hasOlder,
  );
  RoomSyncRow copyWithCompanion(RoomSyncStatesCompanion data) {
    return RoomSyncRow(
      rid: data.rid.present ? data.rid.value : this.rid,
      updatedCursor: data.updatedCursor.present
          ? data.updatedCursor.value
          : this.updatedCursor,
      deletedCursor: data.deletedCursor.present
          ? data.deletedCursor.value
          : this.deletedCursor,
      olderCursor: data.olderCursor.present
          ? data.olderCursor.value
          : this.olderCursor,
      hasOlder: data.hasOlder.present ? data.hasOlder.value : this.hasOlder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoomSyncRow(')
          ..write('rid: $rid, ')
          ..write('updatedCursor: $updatedCursor, ')
          ..write('deletedCursor: $deletedCursor, ')
          ..write('olderCursor: $olderCursor, ')
          ..write('hasOlder: $hasOlder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(rid, updatedCursor, deletedCursor, olderCursor, hasOlder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoomSyncRow &&
          other.rid == this.rid &&
          other.updatedCursor == this.updatedCursor &&
          other.deletedCursor == this.deletedCursor &&
          other.olderCursor == this.olderCursor &&
          other.hasOlder == this.hasOlder);
}

class RoomSyncStatesCompanion extends UpdateCompanion<RoomSyncRow> {
  final Value<String> rid;
  final Value<int?> updatedCursor;
  final Value<int?> deletedCursor;
  final Value<String?> olderCursor;
  final Value<bool> hasOlder;
  final Value<int> rowid;
  const RoomSyncStatesCompanion({
    this.rid = const Value.absent(),
    this.updatedCursor = const Value.absent(),
    this.deletedCursor = const Value.absent(),
    this.olderCursor = const Value.absent(),
    this.hasOlder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoomSyncStatesCompanion.insert({
    required String rid,
    this.updatedCursor = const Value.absent(),
    this.deletedCursor = const Value.absent(),
    this.olderCursor = const Value.absent(),
    required bool hasOlder,
    this.rowid = const Value.absent(),
  }) : rid = Value(rid),
       hasOlder = Value(hasOlder);
  static Insertable<RoomSyncRow> custom({
    Expression<String>? rid,
    Expression<int>? updatedCursor,
    Expression<int>? deletedCursor,
    Expression<String>? olderCursor,
    Expression<bool>? hasOlder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (rid != null) 'rid': rid,
      if (updatedCursor != null) 'updated_cursor': updatedCursor,
      if (deletedCursor != null) 'deleted_cursor': deletedCursor,
      if (olderCursor != null) 'older_cursor': olderCursor,
      if (hasOlder != null) 'has_older': hasOlder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoomSyncStatesCompanion copyWith({
    Value<String>? rid,
    Value<int?>? updatedCursor,
    Value<int?>? deletedCursor,
    Value<String?>? olderCursor,
    Value<bool>? hasOlder,
    Value<int>? rowid,
  }) {
    return RoomSyncStatesCompanion(
      rid: rid ?? this.rid,
      updatedCursor: updatedCursor ?? this.updatedCursor,
      deletedCursor: deletedCursor ?? this.deletedCursor,
      olderCursor: olderCursor ?? this.olderCursor,
      hasOlder: hasOlder ?? this.hasOlder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (rid.present) {
      map['rid'] = Variable<String>(rid.value);
    }
    if (updatedCursor.present) {
      map['updated_cursor'] = Variable<int>(updatedCursor.value);
    }
    if (deletedCursor.present) {
      map['deleted_cursor'] = Variable<int>(deletedCursor.value);
    }
    if (olderCursor.present) {
      map['older_cursor'] = Variable<String>(olderCursor.value);
    }
    if (hasOlder.present) {
      map['has_older'] = Variable<bool>(hasOlder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoomSyncStatesCompanion(')
          ..write('rid: $rid, ')
          ..write('updatedCursor: $updatedCursor, ')
          ..write('deletedCursor: $deletedCursor, ')
          ..write('olderCursor: $olderCursor, ')
          ..write('hasOlder: $hasOlder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncMarksTable extends SyncMarks
    with TableInfo<$SyncMarksTable, SyncMarkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncMarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<int> value = GeneratedColumn<int>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_marks';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncMarkRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SyncMarkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncMarkRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SyncMarksTable createAlias(String alias) {
    return $SyncMarksTable(attachedDatabase, alias);
  }
}

class SyncMarkRow extends DataClass implements Insertable<SyncMarkRow> {
  final String key;
  final int value;
  const SyncMarkRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<int>(value);
    return map;
  }

  SyncMarksCompanion toCompanion(bool nullToAbsent) {
    return SyncMarksCompanion(key: Value(key), value: Value(value));
  }

  factory SyncMarkRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncMarkRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<int>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<int>(value),
    };
  }

  SyncMarkRow copyWith({String? key, int? value}) =>
      SyncMarkRow(key: key ?? this.key, value: value ?? this.value);
  SyncMarkRow copyWithCompanion(SyncMarksCompanion data) {
    return SyncMarkRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncMarkRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncMarkRow &&
          other.key == this.key &&
          other.value == this.value);
}

class SyncMarksCompanion extends UpdateCompanion<SyncMarkRow> {
  final Value<String> key;
  final Value<int> value;
  final Value<int> rowid;
  const SyncMarksCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncMarksCompanion.insert({
    required String key,
    required int value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SyncMarkRow> custom({
    Expression<String>? key,
    Expression<int>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncMarksCompanion copyWith({
    Value<String>? key,
    Value<int>? value,
    Value<int>? rowid,
  }) {
    return SyncMarksCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<int>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncMarksCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ServerCacheTable extends ServerCache
    with TableInfo<$ServerCacheTable, ServerCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ServerCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [kind, id, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'server_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<ServerCacheRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {kind, id};
  @override
  ServerCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ServerCacheRow(
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $ServerCacheTable createAlias(String alias) {
    return $ServerCacheTable(attachedDatabase, alias);
  }
}

class ServerCacheRow extends DataClass implements Insertable<ServerCacheRow> {
  final String kind;
  final String id;

  /// Wartość ustawienia albo lista ról jako JSON.
  final String value;
  const ServerCacheRow({
    required this.kind,
    required this.id,
    required this.value,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['kind'] = Variable<String>(kind);
    map['id'] = Variable<String>(id);
    map['value'] = Variable<String>(value);
    return map;
  }

  ServerCacheCompanion toCompanion(bool nullToAbsent) {
    return ServerCacheCompanion(
      kind: Value(kind),
      id: Value(id),
      value: Value(value),
    );
  }

  factory ServerCacheRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ServerCacheRow(
      kind: serializer.fromJson<String>(json['kind']),
      id: serializer.fromJson<String>(json['id']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'kind': serializer.toJson<String>(kind),
      'id': serializer.toJson<String>(id),
      'value': serializer.toJson<String>(value),
    };
  }

  ServerCacheRow copyWith({String? kind, String? id, String? value}) =>
      ServerCacheRow(
        kind: kind ?? this.kind,
        id: id ?? this.id,
        value: value ?? this.value,
      );
  ServerCacheRow copyWithCompanion(ServerCacheCompanion data) {
    return ServerCacheRow(
      kind: data.kind.present ? data.kind.value : this.kind,
      id: data.id.present ? data.id.value : this.id,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ServerCacheRow(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(kind, id, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServerCacheRow &&
          other.kind == this.kind &&
          other.id == this.id &&
          other.value == this.value);
}

class ServerCacheCompanion extends UpdateCompanion<ServerCacheRow> {
  final Value<String> kind;
  final Value<String> id;
  final Value<String> value;
  final Value<int> rowid;
  const ServerCacheCompanion({
    this.kind = const Value.absent(),
    this.id = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ServerCacheCompanion.insert({
    required String kind,
    required String id,
    required String value,
    this.rowid = const Value.absent(),
  }) : kind = Value(kind),
       id = Value(id),
       value = Value(value);
  static Insertable<ServerCacheRow> custom({
    Expression<String>? kind,
    Expression<String>? id,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (kind != null) 'kind': kind,
      if (id != null) 'id': id,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ServerCacheCompanion copyWith({
    Value<String>? kind,
    Value<String>? id,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return ServerCacheCompanion(
      kind: kind ?? this.kind,
      id: id ?? this.id,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ServerCacheCompanion(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$RcDatabase extends GeneratedDatabase {
  _$RcDatabase(QueryExecutor e) : super(e);
  late final MessageFts messageFts = MessageFts(this);
  late final $SearchDocsTable searchDocs = $SearchDocsTable(this);
  late final Trigger searchDocsInsert = Trigger(
    'CREATE TRIGGER search_docs_insert AFTER INSERT ON search_docs BEGIN INSERT INTO message_fts ("rowid", body) VALUES (new.docid, new.body); END',
    'search_docs_insert',
  );
  late final Trigger searchDocsDelete = Trigger(
    'CREATE TRIGGER search_docs_delete AFTER DELETE ON search_docs BEGIN INSERT INTO message_fts (message_fts, "rowid", body) VALUES (\'delete\', old.docid, old.body); END',
    'search_docs_delete',
  );
  late final Trigger searchDocsUpdate = Trigger(
    'CREATE TRIGGER search_docs_update AFTER UPDATE OF body ON search_docs WHEN old.body IS NOT new.body BEGIN INSERT INTO message_fts (message_fts, "rowid", body) VALUES (\'delete\', old.docid, old.body); INSERT INTO message_fts ("rowid", body) VALUES (new.docid, new.body); END',
    'search_docs_update',
  );
  late final $MessagesTable messages = $MessagesTable(this);
  late final Trigger messagesUnindex = Trigger(
    'CREATE TRIGGER messages_unindex AFTER DELETE ON messages BEGIN DELETE FROM search_docs WHERE message_id = old.id; END',
    'messages_unindex',
  );
  late final $RoomsTable rooms = $RoomsTable(this);
  late final $SubscriptionsTable subscriptions = $SubscriptionsTable(this);
  late final $TombstonesTable tombstones = $TombstonesTable(this);
  late final $RoomSyncStatesTable roomSyncStates = $RoomSyncStatesTable(this);
  late final $SyncMarksTable syncMarks = $SyncMarksTable(this);
  late final $ServerCacheTable serverCache = $ServerCacheTable(this);
  late final Index subscriptionsRid = Index(
    'subscriptions_rid',
    'CREATE UNIQUE INDEX subscriptions_rid ON subscriptions (rid)',
  );
  late final Index messagesTimeline = Index(
    'messages_timeline',
    'CREATE INDEX messages_timeline ON messages (rid, ts, id)',
  );
  late final Index messagesThread = Index(
    'messages_thread',
    'CREATE INDEX messages_thread ON messages (thread_id, ts)',
  );
  late final Index messagesDelivery = Index(
    'messages_delivery',
    'CREATE INDEX messages_delivery ON messages (delivery)',
  );
  late final Index messagesE2e = Index(
    'messages_e2e',
    'CREATE INDEX messages_e2e ON messages (e2e, rid) WHERE e2e IS NOT NULL',
  );
  late final Index searchDocsMessage = Index(
    'search_docs_message',
    'CREATE UNIQUE INDEX search_docs_message ON search_docs (message_id)',
  );
  late final Index searchDocsRoom = Index(
    'search_docs_room',
    'CREATE INDEX search_docs_room ON search_docs (rid, docid)',
  );
  late final Index searchDocsAuthor = Index(
    'search_docs_author',
    'CREATE INDEX search_docs_author ON search_docs (author_id, docid)',
  );
  late final Index tombstonesRid = Index(
    'tombstones_rid',
    'CREATE INDEX tombstones_rid ON tombstones (rid)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    messageFts,
    searchDocs,
    searchDocsInsert,
    searchDocsDelete,
    searchDocsUpdate,
    messages,
    messagesUnindex,
    rooms,
    subscriptions,
    tombstones,
    roomSyncStates,
    syncMarks,
    serverCache,
    subscriptionsRid,
    messagesTimeline,
    messagesThread,
    messagesDelivery,
    messagesE2e,
    searchDocsMessage,
    searchDocsRoom,
    searchDocsAuthor,
    tombstonesRid,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'search_docs',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [TableUpdate('message_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'search_docs',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('message_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'search_docs',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [TableUpdate('message_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'messages',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('search_docs', kind: UpdateKind.delete)],
    ),
  ]);
}
