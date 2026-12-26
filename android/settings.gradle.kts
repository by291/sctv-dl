pluginManagement {
    // Share convention plugins via composite build so modules declare clean plugin aliases.
    includeBuild("build-logic")

    repositories {
        google {
            content {
                includeGroupByRegex("androidx.*")
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)

    repositories {
        google {
            content {
                includeGroupByRegex("androidx.*")
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
            }
        }
        mavenCentral()
    }
}

rootProject.name = "SctvDl"

// Enables type-safe project references such as projects.core.model across module build scripts.
enableFeaturePreview("TYPESAFE_PROJECT_ACCESSORS")

// Final 5-module topology: 1 application module + 4 cohesive core modules
include(":app")
include(":core:model")
include(":core:data")
include(":core:media")
include(":core:ui")
