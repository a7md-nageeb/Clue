package com.forgottenthings.forgotten_things

import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.SignOutScope
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.providers.builtin.Email
import io.github.jan.supabase.auth.status.SessionStatus
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNot
import kotlinx.coroutines.flow.map

/**
 * Sign-in on top of Supabase Auth. Same as ClueAuth.swift. supabase-kt keeps
 * the session in the app's private preferences. Google and Apple come with
 * the sign-in screen.
 */
class ClueAuth(val client: SupabaseClient) {
    /** The signed-in account's id, lowercased to match `items.user_id`. */
    val currentUserId: String? get() = client.auth.currentUserOrNull()?.id?.lowercase()

    /** The account id each time it changes, once the stored session has loaded. */
    val userIds: Flow<String?> = client.auth.sessionStatus
        .filterNot { it is SessionStatus.Initializing }
        .map { (it as? SessionStatus.Authenticated)?.session?.user?.id?.lowercase() }
        .distinctUntilChanged()

    suspend fun awaitInitialization() = client.auth.awaitInitialization()

    suspend fun signIn(email: String, password: String) = client.auth.signInWith(Email) {
        this.email = email
        this.password = password
    }

    /** Creates an account. Supabase emails a confirmation link first. */
    suspend fun signUp(email: String, password: String) {
        client.auth.signUpWith(Email) {
            this.email = email
            this.password = password
        }
    }

    /** Signs in with the refresh token the Flutter app left behind, so the update doesn't sign anyone out. */
    suspend fun restoreLegacySession(refreshToken: String) {
        val session = client.auth.refreshSession(refreshToken)
        client.auth.importSession(session)
    }

    /** Ends the session on this device. */
    suspend fun signOut() = client.auth.signOut(SignOutScope.LOCAL)
}
