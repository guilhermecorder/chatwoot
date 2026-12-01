import { mount } from '@vue/test-utils';
import AnexoBalao from '../conversas/AnexoBalao.vue';

const factory = (anexo, props = {}) =>
  mount(AnexoBalao, {
    props: { anexo, ...props },
    attachTo: document.body,
  });

// 📎 01/12 (LIFE): áudio, foto, vídeo e PDF dentro do balão do Meu Painel
describe('AnexoBalao', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  it('áudio: player ali mesmo e o que a IA ouviu embaixo', () => {
    const w = factory({
      id: 1,
      file_type: 'audio',
      data_url: 'https://x/audio.ogg',
      transcribed_text: 'Minha conta vem uns 300 reais',
    });
    const audio = w.find('[data-test="anexo-audio"]');
    expect(audio.exists()).toBe(true);
    expect(audio.attributes('src')).toBe('https://x/audio.ogg');
    expect(audio.attributes('controls')).toBeDefined();
    expect(w.find('[data-test="anexo-transcricao"]').text()).toContain(
      'Minha conta vem uns 300 reais'
    );
    w.unmount();
  });

  it('áudio sem transcrição: só o player', () => {
    const w = factory({
      id: 1,
      file_type: 'audio',
      data_url: 'https://x/a.ogg',
    });
    expect(w.find('[data-test="anexo-audio"]').exists()).toBe(true);
    expect(w.find('[data-test="anexo-transcricao"]').exists()).toBe(false);
    w.unmount();
  });

  it('imagem: miniatura que abre a foto', () => {
    const w = factory({
      id: 2,
      file_type: 'image',
      data_url: 'https://x/foto.jpg',
      thumb_url: 'https://x/mini.jpg',
    });
    expect(w.find('[data-test="anexo-imagem"]').attributes('src')).toBe(
      'https://x/mini.jpg'
    );
    w.unmount();
  });

  it('PDF: cartão, leitor por cima da tela e o que a IA leu', async () => {
    const w = factory({
      id: 3,
      file_type: 'file',
      content_type: 'application/pdf',
      extension: 'pdf',
      file_size: 248000,
      data_url: 'https://x/conta.pdf',
      transcribed_text: 'Conta: consumo 350 kWh, valor R$ 289,90',
    });
    expect(w.find('[data-test="anexo-pdf"]').text()).toContain('242 KB');
    expect(w.find('[data-test="anexo-pdf-lido"]').text()).toContain(
      'consumo 350 kWh'
    );
    expect(document.querySelector('[data-test="leitor-pdf"]')).toBeNull();

    await w.find('[data-test="anexo-pdf-abrir"]').trigger('click');
    const leitor = document.querySelector('[data-test="leitor-pdf"]');
    expect(leitor).not.toBeNull();
    expect(leitor.querySelector('iframe').getAttribute('src')).toBe(
      'https://x/conta.pdf'
    );

    leitor.querySelector('[data-test="leitor-pdf-fechar"]').click();
    await w.vm.$nextTick();
    expect(document.querySelector('[data-test="leitor-pdf"]')).toBeNull();
    w.unmount();
  });

  it('PDF com texto longo: só o resumo, o texto inteiro atrás do "ver mais"', async () => {
    const w = factory({
      id: 6,
      file_type: 'file',
      content_type: 'application/pdf',
      data_url: 'https://x/conta.pdf',
      transcribed_text:
        'Conta de energia da CPFL. · Conta: consumo 245 kWh, valor R$ 256,04 · Texto: DANF3E DOCUMENTO AUXILIAR',
    });
    const resumo = w.find('[data-test="anexo-lido-resumo"]').text();
    expect(resumo).toContain('Conta: consumo 245 kWh');
    expect(resumo).not.toContain('DANF3E');
    expect(w.find('[data-test="anexo-lido-resto"]').exists()).toBe(false);

    await w.find('[data-test="anexo-lido-mais"]').trigger('click');
    expect(w.find('[data-test="anexo-lido-resto"]').text()).toContain(
      'Texto: DANF3E'
    );
    expect(w.find('[data-test="anexo-lido-mais"]').text()).toBe('ver menos');
    w.unmount();
  });

  it('PDF com leitura curta: sem "ver mais"', () => {
    const w = factory({
      id: 7,
      file_type: 'file',
      extension: 'pdf',
      data_url: 'https://x/a.pdf',
      transcribed_text: 'Proposta da Life Energia Solar.',
    });
    expect(w.find('[data-test="anexo-lido-mais"]').exists()).toBe(false);
    w.unmount();
  });

  it('arquivo que não é PDF, localização e contato: link como antes', () => {
    const w = factory({
      id: 4,
      file_type: 'file',
      content_type: 'application/zip',
      data_url: 'https://x/a.zip',
    });
    expect(w.find('[data-test="anexo-pdf"]').exists()).toBe(false);
    expect(w.find('[data-test="anexo-link"]').text()).toContain('Arquivo');
    w.unmount();
    const loc = factory({
      id: 5,
      file_type: 'location',
      data_url: 'https://maps',
    });
    expect(loc.find('[data-test="anexo-link"]').text()).toContain(
      'Localização'
    );
    loc.unmount();
  });
});
