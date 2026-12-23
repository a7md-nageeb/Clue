using Microsoft.Data.Sqlite;

namespace Clue.Core;

/// <summary>
/// The notes database: one connection, used from one caller at a time.
/// Every write runs in a transaction and wakes observers.
/// Timestamps are Unix milliseconds.
/// </summary>
public sealed class ClueDatabase : IDisposable
{
    private readonly SqliteConnection connection;
    private readonly SemaphoreSlim mutex = new(1, 1);
    private long version;

    public event Action? Changed;

    private ClueDatabase(SqliteConnection connection) => this.connection = connection;

    public async Task<T> ReadAsync<T>(Func<Db, T> block)
    {
        await mutex.WaitAsync().ConfigureAwait(false);
        try { return block(new Db(connection)); }
        finally { mutex.Release(); }
    }

    public async Task<T> WriteAsync<T>(Func<Db, T> block)
    {
        await mutex.WaitAsync().ConfigureAwait(false);
        try
        {
            using var tx = connection.BeginTransaction();
            var db = new Db(connection, tx);
            var result = block(db);
            tx.Commit();
            version++;
            Changed?.Invoke();
            return result;
        }
        finally { mutex.Release(); }
    }

    public Task WriteAsync(Action<Db> block) => WriteAsync(db => { block(db); return 0; });

    public void Dispose()
    {
        connection.Dispose();
        mutex.Dispose();
    }

    public static ClueDatabase Open(string path)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
        var connection = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadWriteCreate,
            Pooling = false,
        }.ToString());
        connection.Open();
        using (var cmd = connection.CreateCommand())
        {
            cmd.CommandText = "PRAGMA journal_mode = WAL";
            cmd.ExecuteNonQuery();
        }
        return Prepare(connection);
    }

    public static ClueDatabase InMemory()
    {
        var connection = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = $"clue-{Guid.NewGuid():N}",
            Mode = SqliteOpenMode.Memory,
            Cache = SqliteCacheMode.Shared,
            Pooling = false,
        }.ToString());
        connection.Open();
        return Prepare(connection);
    }

    private static ClueDatabase Prepare(SqliteConnection connection)
    {
        using (var cmd = connection.CreateCommand())
        {
            cmd.CommandText = "PRAGMA foreign_keys = ON";
            cmd.ExecuteNonQuery();
        }
        Migrate(connection);
        return new ClueDatabase(connection);
    }

    private static void Migrate(SqliteConnection connection)
    {
        long current;
        using (var cmd = connection.CreateCommand())
        {
            cmd.CommandText = "PRAGMA user_version";
            current = (long)(cmd.ExecuteScalar() ?? 0L);
        }

        if (current < 1)
        {
            Exec(connection, "BEGIN IMMEDIATE");
            foreach (var statement in SchemaV1.Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
                Exec(connection, statement);
            Exec(connection, "PRAGMA user_version = 1");
            Exec(connection, "COMMIT");
        }
        if (current < 2)
        {
            Exec(connection, "BEGIN IMMEDIATE");
            Exec(connection, "ALTER TABLE items ADD COLUMN icon_color TEXT");
            Exec(connection, "PRAGMA user_version = 2");
            Exec(connection, "COMMIT");
        }
        if (current < 3)
        {
            Exec(connection, "BEGIN IMMEDIATE");
            Exec(connection, "ALTER TABLE items ADD COLUMN file TEXT");
            Exec(connection, "CREATE TABLE file_uploads (file_id TEXT NOT NULL PRIMARY KEY, state TEXT NOT NULL CHECK (state IN ('uploaded', 'missing')))");
            Exec(connection, "DELETE FROM item_sync_checkpoints");
            Exec(connection, "PRAGMA user_version = 3");
            Exec(connection, "COMMIT");
        }
    }

    private static void Exec(SqliteConnection connection, string sql)
    {
        using var cmd = connection.CreateCommand();
        cmd.CommandText = sql;
        cmd.ExecuteNonQuery();
    }

    private const string SchemaV1 = """
        CREATE TABLE items (
          id TEXT NOT NULL PRIMARY KEY,
          user_id TEXT,
          title TEXT NOT NULL,
          content TEXT NOT NULL,
          search_title TEXT NOT NULL DEFAULT '',
          search_content TEXT NOT NULL DEFAULT '',
          icon TEXT,
          is_pinned INTEGER NOT NULL DEFAULT 0,
          show_in_menu_bar INTEGER NOT NULL DEFAULT 1,
          show_archived_in_menu_bar INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted_at INTEGER,
          archived_at INTEGER,
          server_revision INTEGER,
          sync_status TEXT NOT NULL CHECK (sync_status IN
            ('synced', 'pending_insert', 'pending_update', 'pending_delete'))
        );
        CREATE INDEX items_active_order ON items
          (user_id, is_pinned DESC, created_at DESC)
          WHERE deleted_at IS NULL AND archived_at IS NULL;
        CREATE INDEX items_archive_order ON items (user_id, archived_at DESC)
          WHERE deleted_at IS NULL AND archived_at IS NOT NULL;
        CREATE INDEX items_pending_sync ON items (user_id)
          WHERE sync_status != 'synced';
        CREATE TABLE item_sync_checkpoints (
          user_id TEXT NOT NULL PRIMARY KEY,
          cursor INTEGER NOT NULL
        );
        CREATE TABLE app_meta (
          key TEXT NOT NULL PRIMARY KEY,
          value TEXT NOT NULL
        )
        """;
}

/// <summary>SQL helpers on the open connection.</summary>
public sealed class Db
{
    private readonly SqliteConnection connection;
    private readonly SqliteTransaction? transaction;

    internal Db(SqliteConnection connection, SqliteTransaction? transaction = null)
    {
        this.connection = connection;
        this.transaction = transaction;
    }

    public void Execute(string sql, params object?[] args)
    {
        using var cmd = Command(sql, args);
        cmd.ExecuteNonQuery();
    }

    public List<T> Query<T>(string sql, Func<Row, T> map, params object?[] args)
    {
        using var cmd = Command(sql, args);
        using var reader = cmd.ExecuteReader();
        var rows = new List<T>();
        var row = new Row(reader);
        while (reader.Read()) rows.Add(map(row));
        return rows;
    }

    public T? QueryOne<T>(string sql, Func<Row, T> map, params object?[] args) where T : class
    {
        var rows = Query(sql, map, args);
        return rows.Count == 0 ? null : rows[0];
    }

    public T? QueryOneValue<T>(string sql, Func<Row, T> map, params object?[] args) where T : struct
    {
        var rows = Query(sql, map, args);
        return rows.Count == 0 ? null : rows[0];
    }

    public int Changes()
    {
        using var cmd = Command("SELECT changes()", []);
        return Convert.ToInt32(cmd.ExecuteScalar());
    }

    private SqliteCommand Command(string sql, object?[] args)
    {
        var cmd = connection.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = sql;
        for (var i = 0; i < args.Length; i++)
        {
            var p = cmd.CreateParameter();
            p.ParameterName = $"${i + 1}";
            p.Value = args[i] switch
            {
                null => DBNull.Value,
                bool flag => flag ? 1 : 0,
                _ => args[i]!,
            };
            cmd.Parameters.Add(p);
        }
        // Microsoft.Data.Sqlite uses @ or $ names. Rewrite ? placeholders.
        if (sql.Contains('?'))
        {
            var n = 0;
            cmd.CommandText = string.Concat(sql.Select(c => c == '?' ? $"${++n}" : c.ToString()));
        }
        return cmd;
    }
}

public sealed class Row
{
    private readonly SqliteDataReader reader;
    private Dictionary<string, int>? indexes;

    internal Row(SqliteDataReader reader) => this.reader = reader;

    private int Index(string name)
    {
        indexes ??= Enumerable.Range(0, reader.FieldCount).ToDictionary(reader.GetName, i => i, StringComparer.OrdinalIgnoreCase);
        return indexes.TryGetValue(name, out var i) ? i : throw new InvalidOperationException($"No column {name}");
    }

    public bool IsNull(string name) => reader.IsDBNull(Index(name));
    public string String(string name) => reader.GetString(Index(name));
    public string? StringOrNull(string name) => IsNull(name) ? null : String(name);
    public long Long(string name) => reader.GetInt64(Index(name));
    public long? LongOrNull(string name) => IsNull(name) ? null : Long(name);
    public bool Bool(string name) => Long(name) != 0;
}
