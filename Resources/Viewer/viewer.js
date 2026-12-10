/* global BpmnJS */
(() => {
  'use strict';

  const viewer = new BpmnJS({ container: '#canvas' });
  const status = document.querySelector('#status');
  const diagrams = document.querySelector('#diagrams');
  let generation = 0;
  let pending = Promise.resolve();

  function notify(message) {
    window.webkit?.messageHandlers?.viewer?.postMessage(message);
  }

  function fit() {
    if (viewer.getDefinitions()) viewer.get('canvas').zoom('fit-viewport', 'auto');
  }

  function showError(message) {
    status.textContent = message;
    status.className = 'error';
    status.hidden = false;
  }

  async function render(xml, filename, request, requestID) {
    document.querySelector('#filename').textContent = filename;
    document.querySelector('#diagram-label').hidden = true;
    status.className = '';
    status.textContent = 'Loading diagram…';
    status.hidden = false;
    viewer.clear();

    try {
      // BPMN diagrams have no need for document types or XML entity declarations.
      if (/<!\s*(?:DOCTYPE|ENTITY)\b/i.test(xml)) {
        throw new Error('XML document types and entity declarations are not supported.');
      }
      const { warnings } = await viewer.importXML(xml);
      if (request !== generation) return;
      const definitions = viewer.getDefinitions();
      const available = definitions.diagrams || [];
      diagrams.replaceChildren(...available.map((diagram, i) => {
        const option = document.createElement('option');
        option.value = String(i);
        option.textContent = diagram.name || diagram.id || `Diagram ${i + 1}`;
        return option;
      }));
      document.querySelector('#diagram-label').hidden = available.length < 2;
      fit();
      status.hidden = true;
      notify({ type: 'rendered', warnings: warnings.length, requestID });
    } catch (error) {
      if (request !== generation) return;
      viewer.clear();
      showError(`Unable to display this BPMN diagram.\n${error.message || error}\n\nThe file must contain BPMN 2.0 diagram layout information (BPMN DI).`);
      notify({ type: 'error', message: status.textContent, requestID });
    }
  }

  window.bpmnPreview = {
    load(xml, filename, requestID = '') {
      const request = ++generation;
      // Serialize imports: bpmn-js shares one canvas and importXML is asynchronous.
      pending = pending.then(() => render(xml, filename, request, requestID));
      return pending;
    },
    showError(message) {
      ++generation;
      pending = pending.then(() => {
        viewer.clear();
        showError(message);
      });
      return pending;
    }
  };

  document.querySelector('#fit').addEventListener('click', fit);
  for (const [id, factor] of [['zoom-in', 1.25], ['zoom-out', 0.8]]) {
    document.getElementById(id).addEventListener('click', () => {
      if (!viewer.getDefinitions()) return;
      const canvas = viewer.get('canvas');
      canvas.zoom(Math.max(0.1, Math.min(10, canvas.zoom() * factor)));
    });
  }
  diagrams.addEventListener('change', () => {
    const diagram = viewer.getDefinitions()?.diagrams[Number(diagrams.value)];
    if (!diagram) return;
    pending = pending.then(async () => {
      try {
        await viewer.open(diagram);
        fit();
      } catch (error) {
        showError(String(error.message || error));
      }
    });
  });
  new ResizeObserver(() => { if (status.hidden) fit(); }).observe(document.querySelector('#canvas'));
  notify({ type: 'ready' });
})();
