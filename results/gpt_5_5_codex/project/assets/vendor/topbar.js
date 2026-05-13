// Minimal topbar vendored copy (MIT). Phoenix generators typically vendor this file.
// Source: https://github.com/buunguyen/topbar
export default (function () {
  var canvas,
    progressTimerId,
    fadeTimerId,
    currentProgress,
    showing,
    addEventListener = function (elem, type, handler) {
      if (elem.addEventListener) elem.addEventListener(type, handler, false)
      else if (elem.attachEvent) elem.attachEvent("on" + type, handler)
      else elem["on" + type] = handler
    },
    removeEventListener = function (elem, type, handler) {
      if (elem.removeEventListener) elem.removeEventListener(type, handler, false)
      else if (elem.detachEvent) elem.detachEvent("on" + type, handler)
      else delete elem["on" + type]
    },
    addClass = function (elem, className) {
      if (elem.classList) return elem.classList.add(className)
      elem.className += " " + className
    },
    removeClass = function (elem, className) {
      if (elem.classList) return elem.classList.remove(className)
      elem.className = elem.className.replace(new RegExp("(^|\\s)" + className + "(\\s|$)", "g"), " ")
    },
    createCanvas = function () {
      canvas = document.createElement("canvas")
      canvas.id = "topbar"
      canvas.style.position = "fixed"
      canvas.style.top = "0"
      canvas.style.left = "0"
      canvas.style.zIndex = "999999"
      canvas.style.width = "100%"
      canvas.style.height = "2px"
      canvas.style.opacity = "0"
      canvas.style.pointerEvents = "none"
      canvas.width = 400
      canvas.height = 8
      document.body.appendChild(canvas)
      var ctx = canvas.getContext("2d")
      ctx.scale(1, 1)
      return canvas
    },
    getCanvas = function () {
      return canvas || (canvas = createCanvas())
    },
    clearTimers = function () {
      if (progressTimerId) clearInterval(progressTimerId)
      if (fadeTimerId) clearInterval(fadeTimerId)
      progressTimerId = null
      fadeTimerId = null
    },
    config = {
      barThickness: 2,
      barColors: { 0: "rgba(26,  188, 156, .9)", ".5": "rgba(41,  128, 185, .9)", "1.0": "rgba(231, 76,  60,  .9)" },
      shadowBlur: 10,
      shadowColor: "rgba(0,   0,   0,   .6)",
      className: null,
    },
    repaint = function () {
      var ctx = getCanvas().getContext("2d"),
        barColors = config.barColors,
        barThickness = config.barThickness,
        shadowBlur = config.shadowBlur,
        shadowColor = config.shadowColor
      ctx.clearRect(0, 0, canvas.width, canvas.height)
      ctx.shadowBlur = shadowBlur
      ctx.shadowColor = shadowColor
      var lineGradient = ctx.createLinearGradient(0, 0, canvas.width, 0)
      for (var stop in barColors) lineGradient.addColorStop(stop, barColors[stop])
      ctx.lineWidth = barThickness
      ctx.beginPath()
      ctx.moveTo(0, barThickness / 2)
      ctx.lineTo(Math.ceil(currentProgress * canvas.width), barThickness / 2)
      ctx.strokeStyle = lineGradient
      ctx.stroke()
    },
    createProgressTimer = function () {
      progressTimerId = setInterval(function () {
        if (currentProgress < 1) {
          currentProgress += (1 - currentProgress) / 50
          repaint()
        }
      }, 16)
    },
    createFadeTimer = function () {
      var opacity = 1,
        duration = 200,
        step = 16 / duration
      fadeTimerId = setInterval(function () {
        opacity -= step
        if (opacity <= 0) {
          opacity = 0
          clearTimers()
          canvas.style.opacity = opacity
          showing = false
        } else canvas.style.opacity = opacity
      }, 16)
    },
    setProgress = function (progress) {
      progress = progress > 1 ? 1 : progress
      progress = progress < 0 ? 0 : progress
      currentProgress = progress
      repaint()
      return topbar
    },
    show = function (delay) {
      if (showing) return topbar
      showing = true
      var canvas = getCanvas()
      canvas.style.opacity = "1"
      if (config.className) addClass(document.body, config.className)
      clearTimers()
      currentProgress = 0
      repaint()
      if (delay) {
        setTimeout(function () {
          if (showing) createProgressTimer()
        }, delay)
      } else createProgressTimer()
      return topbar
    },
    hide = function () {
      if (!showing) return topbar
      showing = false
      clearTimers()
      setProgress(1)
      if (config.className) removeClass(document.body, config.className)
      createFadeTimer()
      return topbar
    },
    topbar = {
      config: function (options) {
        for (var key in options) config[key] = options[key]
        return topbar
      },
      show: show,
      hide: hide,
      progress: setProgress,
    }

  if (typeof document !== "undefined") {
    addEventListener(document, "visibilitychange", function () {
      if (document.visibilityState === "hidden") hide()
    })
  }

  return topbar
})()

