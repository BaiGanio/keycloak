// Aperio login: the robot's behaviour from the design page. Decoration only; the form works without it.
// Types the quote, plays the signal waves while it types, and lights the eyes while the email field has focus.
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

  if (!q || !cite || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  var text = q.textContent;
  bot.classList.add("ap-js");
  q.textContent = "";
  setTimeout(function () {
    bot.classList.add("live");
    q.classList.add("typing");
    var i = 0;
    var timer = setInterval(function () {
      q.textContent = text.slice(0, ++i);
      if (i >= text.length) {
        clearInterval(timer);
        setTimeout(function () {
          bot.classList.remove("live");
          q.classList.remove("typing");
          cite.classList.add("on");
        }, 600);
      }
    }, 45);
  }, 600);
});
