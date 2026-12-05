const links = [...document.querySelectorAll('.views a')];
const views = links.map(link => document.querySelector(link.getAttribute('href')));

function updateView() {
  const selected = views.find(view => '#' + view.id === location.hash) ?? views[0];

  views.forEach((view, index) => {
    const active = view === selected;
    view.hidden = !active;
    if (active) links[index].setAttribute('aria-current', 'true');
    else links[index].removeAttribute('aria-current');
  });
}

updateView();
window.addEventListener('hashchange', updateView);
