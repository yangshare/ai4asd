import java.io.File

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

// ── 中文路径兜底（E:\开源项目\自闭症\ai4asd）──────────────────────────
// :app 保持 <flutter>/build/app（flutter 工具按约定路径取 APK）；
// 其余子工程（:jni/:audioplayers_android 等引擎与插件工程，含 CMake 原生构建）
// 构建目录重定向到 ASCII 路径——规避：
//   1) Kotlin 增量编译缓存 .tab 在非 ASCII 路径下无法创建/关闭；
//   2) CMake 生成的 JSON 模型嵌中文路径 → gson MalformedJsonException。
val asciiBuildRoot = "E:/ai4asd-build"

subprojects {
    if (project.name == "app") {
        project.layout.buildDirectory.value(newBuildDir.dir("app"))
    } else {
        project.layout.buildDirectory.value(
            project.layout.projectDirectory.dir("$asciiBuildRoot/${project.name}")
        )
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
    delete(File(asciiBuildRoot))
}
