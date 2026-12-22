const form = document.querySelector('#hello-form');
const input = form.elements.namedItem('name');
const button = form.querySelector('button');
const result = document.querySelector('#result');

function show(message, { isError }) {
  result.textContent = message;
  result.classList.toggle('error', isError);
  input.setAttribute('aria-invalid', String(isError));
}

async function sayHello(name) {
  const response = await fetch(`/hello/${encodeURIComponent(name)}`);
  const body = await response.json();
  if (!response.ok) {
    const issue = body.error.details?.issues?.[0];
    throw new Error(issue?.message ?? body.error.message);
  }
  return body.message;
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  button.disabled = true;
  try {
    show(await sayHello(input.value), { isError: false });
  } catch (error) {
    show(`Error: ${error.message}`, { isError: true });
    input.focus();
  } finally {
    button.disabled = false;
  }
});
