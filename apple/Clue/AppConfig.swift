import Foundation

/// Project settings shared with the Flutter app (lib/core/constants/supabase_constants.dart).
/// The publishable key is meant to ship in clients; row-level security protects the data.
enum AppConfig {
    static let supabaseURL = URL(string: "https://csvescnsdvgwagxfzsje.supabase.co")!
    static let supabaseKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNzdmVzY25zZHZnd2FneGZ6c2plIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzk3MDkxMTYsImV4cCI6MjA5NTI4NTExNn0.g7PmNE9ZNBFOfQ0He2E2akpG7-2M0rGODUakKXT3RTo"
    static let appGroup = "group.com.forgottenthings.forgottenThings"
}
