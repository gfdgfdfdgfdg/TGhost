(() => {
  const section = document.querySelector('.eg-features');
  if (!section) return;
  const tablist = section.querySelector('.eg-tabs');
  const tabs = Array.from(tablist.querySelectorAll('[role="tab"]'));
  const mobile = window.matchMedia('(max-width:780px)');
  const orient = () => tablist.setAttribute('aria-orientation', mobile.matches ? 'horizontal' : 'vertical');
  orient();
  mobile.addEventListener('change', orient);
  function show(next) {
    tabs.forEach(tab => {
      const current = next === tab;
      tab.setAttribute('aria-selected', String(current));
      tab.tabIndex = current ? 0 : -1;
      document.getElementById(tab.getAttribute('aria-controls')).hidden = !current;
    });
  }
  tabs.forEach((tab, index) => {
    tab.addEventListener('click', () => show(tab));
    tab.addEventListener('keydown', event => {
      const firstKey = mobile.matches ? 'ArrowLeft' : 'ArrowUp';
      const lastKey = mobile.matches ? 'ArrowRight' : 'ArrowDown';
      const choices = {Home: 0, End: tabs.length - 1, [firstKey]: (index + tabs.length - 1) % tabs.length, [lastKey]: (index + 1) % tabs.length};
      const next = tabs[choices[event.key]];
      if (!next) return;
      event.preventDefault();
      show(next);
      next.focus();
    });
  });
  const stars = section.querySelector('.eg-stars');
  for (let i = 1; i < 145; ++i) {
    const star = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
    star.setAttribute('cx', (i * 197.86) % 300);
    star.setAttribute('cy', (i * i * 117.07) % 84);
    star.setAttribute('r', .22 + i % 7 * .09);
    star.setAttribute('opacity', .35 + i % 8 * .08);
    stars.append(star);
  }
})();
