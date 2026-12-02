/* Pantalla de entrada de Craftcito (se retira al primer cuadro de Flutter). */
// Nombre letra por letra y burbujas que suben (decoración).
(function () {
  var marca = document.querySelector('#splash .marca');
  'craftcito'.split('').forEach(function (c, i) {
    var s = document.createElement('span');
    s.textContent = c;
    s.style.animationDelay = (0.9 + i * 0.06) + 's';
    marca.appendChild(s);
  });
  var splash = document.getElementById('splash');
  for (var i = 0; i < 12; i++) {
    var b = document.createElement('div');
    var size = 8 + Math.random() * 28;
    b.className = 'burbuja';
    b.style.width = b.style.height = size + 'px';
    b.style.left = (Math.random() * 100) + '%';
    b.style.animationDuration = (5 + Math.random() * 6) + 's';
    b.style.animationDelay = (Math.random() * 4) + 's';
    splash.appendChild(b);
  }
  // Se retira cuando Flutter pinta su primer cuadro, con un mínimo de 1.8 s
  // para que la animación de entrada se vea completa.
  var inicio = Date.now();
  window.addEventListener('flutter-first-frame', function () {
    var espera = Math.max(0, 1800 - (Date.now() - inicio));
    setTimeout(function () {
      splash.classList.add('oculto');
      setTimeout(function () { splash.remove(); }, 700);
    }, espera);
  });
})();
