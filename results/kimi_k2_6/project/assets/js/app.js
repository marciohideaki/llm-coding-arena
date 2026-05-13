let Hooks = {}

Hooks.ChatScroll = {
  mounted() {
    this.scrollToBottom()
  },
  updated() {
    this.scrollToBottom()
  },
  scrollToBottom() {
    const container = this.el.querySelector('.messages-container')
    if (container) {
      container.scrollTop = container.scrollHeight
    }
  }
}

let csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
let liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: Hooks
})

liveSocket.connect()

window.addEventListener("phx:page-loading-start", _info => document.body.classList.add('phx-page-loading'))
window.addEventListener("phx:page-loading-stop", _info => document.body.classList.remove('phx-page-loading'))

window.liveSocket = liveSocket
