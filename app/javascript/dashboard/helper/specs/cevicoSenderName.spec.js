import { senderName, senderVariable, prefillSender } from '../cevicoSenderName';

const BODY =
  'Olá. Aqui é a {{1}} da CEVICO.\n\nGostaria de falar sobre: {{2}}\n\nPodemos iniciar nossa conversa?';

describe('cevicoSenderName', () => {
  it('usa a grafia oficial e tira o ", da CEVICO"', () => {
    expect(senderName({ available_name: 'Elizangela' })).toBe('Elizângela');
    expect(senderName({ available_name: 'Ana Clara' })).toBe('Ana Clara');
    expect(senderName({ available_name: 'Guilherme, da CEVICO' })).toBe(
      'Guilherme'
    );
    expect(senderName(null)).toBe('');
  });

  it('acha o campo de quem fala', () => {
    expect(senderVariable(BODY)).toBe('1');
    expect(senderVariable('Oi, {{1}}! Aqui é o Guilherme.')).toBeNull();
  });

  it('preenche só o campo de quem fala e não apaga o que já foi digitado', () => {
    const params = { body: { 1: '', 2: '' } };
    expect(prefillSender(params, BODY, { name: 'Dalila' }).body).toEqual({
      1: 'Dalila',
      2: '',
    });
    const typed = { body: { 1: 'Laura', 2: '' } };
    expect(prefillSender(typed, BODY, { name: 'Dalila' })).toBe(typed);
    const other = { body: { 1: '' } };
    expect(prefillSender(other, 'Oi, {{1}}!', { name: 'Dalila' })).toBe(other);
  });
});
