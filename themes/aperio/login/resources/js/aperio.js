// Aperio login: the robot's behaviour from the design page. Decoration only; the form works without it.
// Types a random quote (another one on a click on the robot), plays the signal waves while it types, and lights the eyes while the email field has focus.
// With "reduce motion" on, the quote shows at once and nothing moves.
document.addEventListener("DOMContentLoaded", function () {
  var bot = document.querySelector(".ap-bot");
  if (!bot) return;
  var q = bot.querySelector(".ap-recall q");
  var cite = bot.querySelector(".ap-recall cite");
  var field = document.getElementById("username");

  if (field) {
    var on = function () { document.body.classList.add("attend"); };
    var off = function () { document.body.classList.remove("attend"); };
    field.addEventListener("focus", on);
    field.addEventListener("blur", off);
    if (document.activeElement === field) on();
  }

  var me = bot.querySelector(".ap-me");
  var list = bot.querySelector(".ap-quotes");
  if (!q || !cite || !me || !list) return;
  var quotes = Array.prototype.map.call(list.content.querySelectorAll("p"), function (p) {
    return { text: p.textContent, by: p.getAttribute("data-by") };
  });
  if (!quotes.length) return;

  var still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var recall = bot.querySelector(".ap-recall");
  var current = -1;
  var typing = 0;
  var pause = 0;

  function show(text, by) {
    clearInterval(typing);
    clearTimeout(pause);
    cite.classList.remove("on");
    cite.textContent = by;
    if (still) {
      q.textContent = text;
      cite.classList.add("on");
      return;
    }
    q.textContent = "";
    bot.classList.add("live");
    q.classList.add("typing");
    var i = 0;
    typing = setInterval(function () {
      q.textContent = text.slice(0, ++i);
      if (i >= text.length) {
        clearInterval(typing);
        pause = setTimeout(function () {
          bot.classList.remove("live");
          q.classList.remove("typing");
          cite.classList.add("on");
        }, 600);
      }
    }, 45);
  }

  function next() {
    var n = Math.floor(Math.random() * quotes.length);
    if (n === current) n = (n + 1) % quotes.length;
    current = n;
    recall.classList.remove("ap-failed");
    show(quotes[n].text, quotes[n].by);
  }

  // After a failed sign-in the bubble keeps the error text until the first click.
  var failed = recall.classList.contains("ap-failed");
  var errorText = q.textContent;
  var errorBy = cite.textContent;
  var start = failed ? function () { show(errorText, errorBy); } : next;

  bot.classList.add("ap-js");
  q.textContent = "";
  if (still) start();
  else pause = setTimeout(start, 600);
  me.addEventListener("click", next);
});
