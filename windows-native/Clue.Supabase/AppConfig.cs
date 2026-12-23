namespace Clue.Supabase;

/// <summary>
/// Supabase project settings, the same on every Clue client.
/// The publishable key is meant to ship in clients; row-level security protects the data.
/// </summary>
public static class AppConfig
{
    public const string SupabaseUrl = "https://csvescnsdvgwagxfzsje.supabase.co";
    public const string SupabaseKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNzdmVzY25zZHZnd2FneGZ6c2plIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzk3MDkxMTYsImV4cCI6MjA5NTI4NTExNn0.g7PmNE9ZNBFOfQ0He2E2akpG7-2M0rGODUakKXT3RTo";
    public const string FilesUrl = "https://clue-files.ahmed-spending-bot.workers.dev";
}
