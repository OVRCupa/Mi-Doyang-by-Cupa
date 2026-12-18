package com.ovrcupa.mi_doyang_app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private val canal = "mi_doyang/archivos"
  private val reqElegirArchivo = 4091
  private var resultadoPendiente: MethodChannel.Result? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
      if (call.method == "elegirExcelOCsv") {
        if (resultadoPendiente != null) {
          result.error("EN_PROGRESO", "Ya hay un selector abierto", null)
          return@setMethodCallHandler
        }
        resultadoPendiente = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
          addCategory(Intent.CATEGORY_OPENABLE)
          type = "*/*"
        }
        startActivityForResult(intent, reqElegirArchivo)
      } else {
        result.notImplemented()
      }
    }
  }

  @Deprecated("Deprecated in Java")
  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    super.onActivityResult(requestCode, resultCode, data)
    if (requestCode != reqElegirArchivo) return
    val pendiente = resultadoPendiente ?: return
    resultadoPendiente = null

    if (resultCode != Activity.RESULT_OK || data?.data == null) {
      pendiente.success(null)
      return
    }
    val uri: Uri = data.data!!
    try {
      var nombre = "archivo.xlsx"
      contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) {
          val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
          if (idx >= 0) nombre = c.getString(idx) ?: nombre
        }
      }
      val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
      if (bytes == null) {
        pendiente.success(null)
      } else {
        pendiente.success(mapOf("nombre" to nombre, "bytes" to bytes))
      }
    } catch (e: Exception) {
      pendiente.error("ERROR_LECTURA", e.message, null)
    }
  }
}
