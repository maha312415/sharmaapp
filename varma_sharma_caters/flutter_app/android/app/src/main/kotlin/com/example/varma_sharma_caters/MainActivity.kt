package com.example.varma_sharma_caters

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.graphics.pdf.PdfRenderer
import android.os.*
import android.print.*
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var saving: Pair<ByteArray, MethodChannel.Result>? = null

    // One worker: PDF work stays off the UI thread and temp files never collide.
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Runs [work] on the worker and answers on the UI thread, also on out-of-memory. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Throwable) {
                main.post { result.error("PDF", e.message, null) }
            }
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "vs/pdf").setMethodCallHandler { call, result ->
            try {
                val pdf = call.argument<ByteArray>("pdf")
                val name = File(call.argument<String>("name") ?: "document.pdf").name
                when (call.method) {
                    "build" -> {
                        val document = call.argument<Map<String, Any>>("document")!!
                        val font = call.argument<ByteArray>("font")!!
                        val logo = call.argument<ByteArray>("logo")!!
                        background(result) { build(document, font, logo) }
                    }
                    "count" -> background(result) { open(pdf!!) { it.pageCount } }
                    "page" -> {
                        val index = call.argument<Int>("index")!!
                        background(result) { open(pdf!!) { render(it, index) } }
                    }
                    "share" -> { share(file(pdf!!, name)); result.success(null) }
                    "print" -> { print(file(pdf!!, name), name); result.success(null) }
                    "save" -> {
                        check(saving == null)
                        saving = pdf!! to result
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE).setType("application/pdf")
                            .putExtra(Intent.EXTRA_TITLE, name), SAVE)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("PDF", e.message, null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE) return super.onActivityResult(requestCode, resultCode, data)
        val (bytes, result) = saving ?: return
        saving = null
        val uri = data?.data
        // A cancelled picker is not an error.
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        background(result) {
            // "wt" truncates when an existing, longer file is overwritten.
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            null
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    private fun file(bytes: ByteArray, name: String) =
        File(File(cacheDir, "pdf").apply { mkdirs() }, name).apply { writeBytes(bytes) }

    private fun <T> open(bytes: ByteArray, use: (PdfRenderer) -> T): T =
        ParcelFileDescriptor.open(file(bytes, "view.pdf"), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use(use)
        }

    private fun render(pdf: PdfRenderer, index: Int): ByteArray = pdf.openPage(index).use { page ->
        val bitmap = Bitmap.createBitmap(page.width * 3, page.height * 3, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.WHITE)
        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }

    private fun share(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.pdfs", file)
        val send = Intent(Intent.ACTION_SEND).setType("application/pdf")
            .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = android.content.ClipData.newRawUri("", uri)
        startActivity(Intent.createChooser(send, null))
    }

    private fun print(file: File, name: String) {
        val adapter = object : PrintDocumentAdapter() {
            override fun onLayout(old: PrintAttributes?, new: PrintAttributes, cancel: CancellationSignal, cb: LayoutResultCallback, extras: Bundle?) {
                if (cancel.isCanceled) return cb.onLayoutCancelled()
                cb.onLayoutFinished(PrintDocumentInfo.Builder(name)
                    .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).build(), true)
            }

            override fun onWrite(pages: Array<out PageRange>, out: ParcelFileDescriptor, cancel: CancellationSignal, cb: WriteResultCallback) {
                try {
                    ParcelFileDescriptor.AutoCloseOutputStream(out.dup()).use { o -> file.inputStream().use { it.copyTo(o) } }
                    cb.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                } catch (e: Exception) {
                    cb.onWriteFailed(e.message)
                }
            }
        }
        (getSystemService(Context.PRINT_SERVICE) as PrintManager).print(name, adapter,
            PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build())
    }

    /** A4 in points. Text is drawn as text (shaped by Android), never as an image. */
    @Suppress("UNCHECKED_CAST")
    private fun build(document: Map<String, Any>, font: ByteArray, logo: ByteArray): ByteArray {
        val face = Typeface.createFromFile(file(font, "font.ttf"))
        val options = BitmapFactory.Options().apply { inSampleSize = 4 }
        val image = BitmapFactory.decodeByteArray(logo, 0, logo.size, options)
        val pdf = PdfDocument()
        val line = Paint().apply { style = Paint.Style.STROKE; color = Color.GRAY; strokeWidth = 0.5f }
        fun paint(size: Float) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = face; textSize = size }
        fun layout(text: String, width: Float, size: Float) = StaticLayout.Builder
            .obtain(text, 0, text.length, paint(size), width.toInt())
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(true).build()

        var number = 0
        lateinit var page: PdfDocument.Page
        var y = 0f
        fun text(value: StaticLayout, x: Float, top: Float) {
            page.canvas.save()
            page.canvas.translate(x, top)
            value.draw(page.canvas)
            page.canvas.restore()
        }
        fun start() {
            page = pdf.startPage(PdfDocument.PageInfo.Builder(595, 842, ++number).create())
            val height = 48f * image.height / image.width
            page.canvas.drawBitmap(image, null, RectF(30f, 24f, 78f, 24f + minOf(height, 48f)), null)
            text(layout(document["title"] as String, 470f, 18f), 92f, 22f)
            text(layout(document["subtitle"] as String, 470f, 11f), 92f, 52f)
            y = 86f
        }
        fun finish() {
            text(layout("பக்கம் $number", 535f, 9f), 30f, 812f)
            pdf.finishPage(page)
        }

        start()
        for (table in document["tables"] as List<Map<String, Any>>) {
            val weights = (table["widths"] as List<Int>)
            val widths = weights.map { 535f * it / weights.sum() }
            fun cells(values: List<String>) = values.mapIndexed { i, v -> layout(v, widths[i] - 8, 9f) }
            fun height(row: List<StaticLayout>) = maxOf(21f, row.maxOf { it.height } + 6f)
            fun box(row: List<StaticLayout>, from: IntArray, to: IntArray, h: Float) {
                var x = 30f
                row.forEachIndexed { i, cell ->
                    page.canvas.drawRect(x, y, x + widths[i], y + h, line)
                    if (to[i] > from[i]) {
                        val top = cell.getLineTop(from[i])
                        page.canvas.save()
                        page.canvas.clipRect(x, y, x + widths[i], y + 3 + cell.getLineBottom(to[i] - 1) - top)
                        page.canvas.translate(x + 4, y + 3 - top)
                        cell.draw(page.canvas)
                        page.canvas.restore()
                    }
                    x += widths[i]
                }
                y += h
            }
            fun draw(row: List<StaticLayout>) =
                box(row, IntArray(row.size), IntArray(row.size) { row[it].lineCount }, height(row))
            val head = cells(table["head"] as List<String>)
            fun heading() {
                text(layout(table["title"] as String, 535f, 11f), 30f, y)
                y += 22
                draw(head)
            }
            // Do not leave a heading alone at the foot of a page.
            val rows = table["rows"] as List<List<String>>
            val first = rows.firstOrNull()?.let { height(cells(it)) } ?: 0f
            val needed = 22f + height(head) + first
            if (y > 700 || (y + needed > 800f && needed <= 800f - 86f)) { finish(); start() }
            heading()
            for (values in rows) {
                val row = cells(values)
                // A row moves to the next page whole; only a row taller than a page is split.
                val from = IntArray(row.size)
                val fresh = 800f - 86f - 22f - height(head)
                while (true) {
                    val room = 800f - y - 6f
                    val rest = row.indices.maxOf { row[it].height - if (from[it] < row[it].lineCount) row[it].getLineTop(from[it]) else row[it].height }
                    val to = IntArray(row.size) { i ->
                        var end = from[i]
                        while (end < row[i].lineCount && row[i].getLineBottom(end) - row[i].getLineTop(from[i]) <= room) end++
                        end
                    }
                    if (maxOf(21f, rest + 6f) <= 800f - y) {
                        box(row, from, to, maxOf(21f, rest + 6f))
                        break
                    }
                    if (rest + 6 > fresh && to.indices.any { to[it] > from[it] }) {
                        box(row, from, to, 800f - y)
                        to.copyInto(from)
                    }
                    finish()
                    start()
                    heading()
                }
            }
            y += 14
        }
        finish()
        return ByteArrayOutputStream().also { pdf.writeTo(it); pdf.close() }.toByteArray()
    }

    private companion object { const val SAVE = 41 }
}
