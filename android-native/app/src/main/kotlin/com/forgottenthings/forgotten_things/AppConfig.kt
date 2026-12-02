package com.forgottenthings.forgotten_things

/**
 * Project settings shared with the Flutter app (lib/core/constants/supabase_constants.dart)
 * and apple/Clue/AppConfig.swift. The publishable key is meant to ship in
 * clients; row-level security protects the data.
 */
object AppConfig {
    const val SUPABASE_URL = "https://csvescnsdvgwagxfzsje.supabase.co"
    const val SUPABASE_HOST = "csvescnsdvgwagxfzsje.supabase.co"
    const val SUPABASE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNzdmVzY25zZHZnd2FneGZ6c2plIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzk3MDkxMTYsImV4cCI6MjA5NTI4NTExNn0.g7PmNE9ZNBFOfQ0He2E2akpG7-2M0rGODUakKXT3RTo"
    /** OAuth redirect, registered in Supabase and in the manifest. */
    const val AUTH_SCHEME = "io.supabase.forgotten-things"
    const val AUTH_HOST = "login-callback"

    /** The Google web client; its ID tokens are what Supabase accepts. Same as the Flutter app. */
    const val GOOGLE_WEB_CLIENT_ID = "398688850525-6vvt83pansdfjcd0ga61r5iih0o51dad.apps.googleusercontent.com"
}
