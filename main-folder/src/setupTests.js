// The test browser has no media queries.
window.matchMedia = () => ({ matches: false, addEventListener() {}, removeEventListener() {} });
