package io.hanlink.hanlink

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

class HanLinkInputService : AccessibilityService() {

    companion object {
        @Volatile
        var instance: HanLinkInputService? = null

        @Volatile
        var lastX: Float = 200f

        @Volatile
        var lastY: Float = 500f
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onUnbind(intent: Intent?): Boolean {
        if (instance === this) {
            instance = null
        }
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // No event processing required; input is driven on demand.
    }

    override fun onInterrupt() {
        // Nothing to interrupt.
    }

    fun mouseMove(nx: Double, ny: Double): Boolean {
        return try {
            val dm = resources.displayMetrics
            val w = dm.widthPixels.coerceAtLeast(1)
            val h = dm.heightPixels.coerceAtLeast(1)
            lastX = (nx * w).coerceIn(0.0, (w - 1).toDouble()).toFloat()
            lastY = (ny * h).coerceIn(0.0, (h - 1).toDouble()).toFloat()
            true
        } catch (e: Exception) {
            false
        }
    }

    fun mouseButton(button: Int, down: Boolean): Boolean {
        return try {
            if (button == 0 && !down) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val path = Path().apply { moveTo(lastX, lastY) }
                    val stroke = GestureDescription.StrokeDescription(path, 0, 90)
                    val gesture = GestureDescription.Builder().addStroke(stroke).build()
                    dispatchGesture(gesture, null, null)
                }
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    fun mouseScroll(dx: Double, dy: Double): Boolean {
        return try {
            if (dx == 0.0 && dy == 0.0) {
                return true
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val dm = resources.displayMetrics
                val width = dm.widthPixels
                val height = dm.heightPixels
                val minBound = 20f
                val maxX = (width - 20).coerceAtLeast(20).toFloat()
                val maxY = (height - 20).coerceAtLeast(20).toFloat()

                val sx = lastX.coerceIn(minBound, maxX)
                val sy = lastY.coerceIn(minBound, maxY)
                val targetX = (sx.toDouble() - dx * 300.0).toFloat().coerceIn(minBound, maxX)
                val targetY = (sy.toDouble() - dy * 300.0).toFloat().coerceIn(minBound, maxY)

                val path = Path().apply {
                    moveTo(sx, sy)
                    lineTo(targetX, targetY)
                }
                val stroke = GestureDescription.StrokeDescription(path, 0, 250)
                val gesture = GestureDescription.Builder().addStroke(stroke).build()
                dispatchGesture(gesture, null, null)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    @Suppress("UNUSED_PARAMETER")
    fun keyEvent(
        key: String,
        down: Boolean,
        ctrl: Boolean = false,
        alt: Boolean = false,
        shift: Boolean = false,
        meta: Boolean = false
    ): Boolean {
        if (!down) {
            return true
        }
        return try {
            when (key) {
                "Escape", "Back" -> {
                    performGlobalAction(GLOBAL_ACTION_BACK)
                }
                "Home" -> {
                    performGlobalAction(GLOBAL_ACTION_HOME)
                }
                "Backspace" -> {
                    val node = findFocusedNode()
                    if (node != null) {
                        val current = node.text?.toString() ?: ""
                        val updated = if (current.isNotEmpty()) {
                            current.substring(0, current.length - 1)
                        } else {
                            ""
                        }
                        setNodeText(node, updated)
                    } else {
                        false
                    }
                }
                "Enter" -> {
                    val node = findFocusedNode()
                    if (node != null) {
                        val current = readEditableText(node)
                        setNodeText(node, current + "\n")
                    } else {
                        false
                    }
                }
                else -> false
            }
        } catch (e: Exception) {
            false
        }
    }

    fun textInput(text: String): Boolean {
        return try {
            val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                ?: return false
            val current = readEditableText(node)
            val newText = current + text
            val args = Bundle().apply {
                putCharSequence(
                    AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                    newText
                )
            }
            node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun findFocusedNode(): AccessibilityNodeInfo? {
        return try {
            rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        } catch (e: Exception) {
            null
        }
    }

    private fun readEditableText(node: AccessibilityNodeInfo): String {
        return try {
            val current = node.text?.toString()
            if (current.isNullOrEmpty()) {
                return ""
            }
            val hint = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                node.hintText?.toString()
            } else {
                null
            }
            if (hint != null && current == hint) "" else current
        } catch (e: Exception) {
            ""
        }
    }

    private fun setNodeText(node: AccessibilityNodeInfo, newText: String): Boolean {
        return try {
            val args = Bundle().apply {
                putCharSequence(
                    AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                    newText
                )
            }
            node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
        } catch (e: Exception) {
            false
        }
    }
}
