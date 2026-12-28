// Konsist architecture test template (gr-kmp). Put it in a JVM test source set of a dedicated
// :konsist-test module so it scans the whole repository, and run it in CI (ARC-01, ARC-03, ARC-06).
// Package names are examples: replace them with the project's. Check the API against the pinned
// Konsist version (1.0 is in beta at the skill's baseline).
package com.example.architecture

import com.lemonappdev.konsist.api.Konsist
import com.lemonappdev.konsist.api.architecture.KoArchitectureCreator.assertArchitecture
import com.lemonappdev.konsist.api.architecture.Layer
import com.lemonappdev.konsist.api.ext.list.withPackage
import com.lemonappdev.konsist.api.verify.assertFalse
import kotlin.test.Test

class ArchitectureTest {
    private val scope = Konsist.scopeFromProduction()

    @Test
    fun `layers depend inward only`() {
        scope.assertArchitecture {
            val domain = Layer("Domain", "com.example..domain..")
            val data = Layer("Data", "com.example..data..")
            val ui = Layer("UI", "com.example..ui..")

            domain.dependsOnNothing()
            data.dependsOn(domain)
            ui.dependsOn(domain)
        }
    }

    @Test
    fun `domain imports no platform, UI or I-O library`() {
        val forbidden = listOf("android.", "androidx.", "io.ktor.", "app.cash.sqldelight.", "androidx.room", "platform.")
        scope.files
            .withPackage("com.example..domain..")
            .assertFalse { file -> file.imports.any { import -> forbidden.any { import.name.startsWith(it) } } }
    }
}
