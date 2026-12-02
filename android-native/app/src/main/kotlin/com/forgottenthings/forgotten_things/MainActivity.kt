package com.forgottenthings.forgotten_things

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.notePage
import kotlinx.coroutines.launch

/**
 * The single activity. For now a plain list that shows the core working
 * (import, database, sync); the Clue screens arrive in the next batches.
 */
class MainActivity : ComponentActivity() {
    private val app get() = application as ClueApp

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { MaterialTheme { Surface(Modifier.fillMaxSize()) { CoreCheck(app) } } }
    }

    override fun onStart() {
        super.onStart()
        if (app.ready.value) app.scope.launch { app.engine.sync() }
    }
}

@Composable
private fun CoreCheck(app: ClueApp) {
    val userId by app.userId.collectAsState()
    val state by app.syncState.collectAsState()
    val notes by remember(userId) { app.store.observe { it.notePage(userId, limit = 200) } }.collectAsState(emptyList())
    Column(Modifier.safeDrawingPadding().padding(16.dp)) {
        Text("Clue native core", style = MaterialTheme.typography.titleLarge)
        Text("Account: ${userId ?: "guest"} · Sync: $state · ${notes.size} notes")
        LazyColumn(Modifier.padding(top = 12.dp)) {
            items(notes, key = { it.id }) { note ->
                Text("${note.icon ?: "note"} · ${note.title.ifEmpty { "(untitled)" }}", Modifier.padding(vertical = 4.dp))
            }
        }
    }
}
