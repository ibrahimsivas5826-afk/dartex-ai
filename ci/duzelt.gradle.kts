
subprojects {
    val duzelt: Project.() -> Unit = {
        try {
            extensions.findByName("android")?.withGroovyBuilder { "compileSdkVersion"(36) }
        } catch (e: Exception) {
            println("compileSdk degistirilemedi: " + name)
        }
    }
    if (state.executed) duzelt() else afterEvaluate { duzelt() }
}
