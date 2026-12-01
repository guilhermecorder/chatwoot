// 🧭 FRASES DO DIA (item 336): uma por dia, a mesma para todo mundo (escolha
// pelo dia do ano). Para trocar, edite aqui; `fonte` aparece pequeno abaixo.
// Dois tipos:
//   • 'filosofia': filósofos, pensadores e cinema. É a ÚNICA que a Vitrine
//     do estilo Novo mostra (12/10 noite: "tirar as bíblicas por enquanto");
//     fraseDoDia(date) sem o tipo continua devolvendo só estas.
//   • 'biblia' (item 438, 30/11): versículos curtos de ânimo, na tradução
//     Almeida Revista e Corrigida (domínio público), para o Meu Painel 3,
//     onde cada pessoa escolhe "Filosofia | Bíblia". `fonte` = a referência.
const FILOSOFIA = [
  {
    texto:
      'Não é porque as coisas são difíceis que não ousamos; é porque não ousamos que elas são difíceis.',
    fonte: 'Sêneca',
  },
  {
    texto:
      'Você tem poder sobre a sua mente, não sobre os acontecimentos. Perceba isso e encontrará força.',
    fonte: 'Marco Aurélio',
  },
  { texto: 'Não explique a sua filosofia. Incorpore-a.', fonte: 'Epicteto' },
  { texto: 'Enquanto esperamos pela vida, a vida passa.', fonte: 'Sêneca' },
  {
    texto:
      'A felicidade da sua vida depende da qualidade dos seus pensamentos.',
    fonte: 'Marco Aurélio',
  },
  {
    texto: 'Não é o que acontece com você, mas como você reage, que importa.',
    fonte: 'Epicteto',
  },
  {
    texto:
      'A sorte é o que acontece quando a preparação encontra a oportunidade.',
    fonte: 'Sêneca',
  },
  { texto: 'Limite-se ao presente.', fonte: 'Marco Aurélio' },
  {
    texto:
      'Primeiro diga a si mesmo o que você seria; depois faça o que tem de fazer.',
    fonte: 'Epicteto',
  },
  {
    texto: 'Não é a quantidade de vida que importa, mas a qualidade.',
    fonte: 'Sêneca',
  },
  {
    texto: 'Se não for certo, não o faça; se não for verdade, não o diga.',
    fonte: 'Marco Aurélio',
  },
  {
    texto:
      'A riqueza não consiste em ter grandes posses, mas em ter poucas necessidades.',
    fonte: 'Epicteto',
  },
  {
    texto:
      'Levante-se de manhã e pense no privilégio que é estar vivo: respirar, pensar, aproveitar, amar.',
    fonte: 'Marco Aurélio',
  },
  { texto: 'Ninguém é livre se não é senhor de si mesmo.', fonte: 'Epicteto' },
  {
    texto:
      'Tudo o que ouvimos é uma opinião, não um fato. Tudo o que vemos é uma perspectiva, não a verdade.',
    fonte: 'Marco Aurélio',
  },
  {
    texto:
      'Dificuldades fortalecem a mente, como o trabalho fortalece o corpo.',
    fonte: 'Sêneca',
  },
  { texto: 'A excelência não é um ato, mas um hábito.', fonte: 'Aristóteles' },
  {
    texto:
      'Não desperdice o que resta da vida com pensamentos sobre os outros.',
    fonte: 'Marco Aurélio',
  },
  {
    texto: 'Se quiser melhorar, aceite parecer tolo em algumas coisas.',
    fonte: 'Epicteto',
  },
  {
    texto: 'Não espere por Platão para construir a sua cidade.',
    fonte: 'Marco Aurélio',
  },
  {
    texto: 'Uma vida sem reflexão não vale a pena ser vivida.',
    fonte: 'Sócrates',
  },
  { texto: 'Conhece-te a ti mesmo.', fonte: 'Sócrates' },
  {
    texto: 'A paciência é amarga, mas o seu fruto é doce.',
    fonte: 'Aristóteles',
  },
  {
    texto:
      'Escolha um trabalho que você ame e não terá de trabalhar um dia sequer.',
    fonte: 'Confúcio',
  },
  {
    texto: 'Não importa a lentidão com que você avance, desde que não pare.',
    fonte: 'Confúcio',
  },
  {
    texto: 'Uma viagem de mil milhas começa com um único passo.',
    fonte: 'Lao Tsé',
  },
  {
    texto:
      'A coragem é a primeira das qualidades humanas, porque garante todas as outras.',
    fonte: 'Aristóteles',
  },
  {
    texto: 'Aquele que tem um porquê para viver suporta quase qualquer como.',
    fonte: 'Friedrich Nietzsche',
  },
  { texto: 'O homem é aquilo que faz repetidamente.', fonte: 'Aristóteles' },
  {
    texto: 'Age de tal modo que a tua ação possa valer como regra para todos.',
    fonte: 'Immanuel Kant',
  },
  { texto: 'A medida do amor é amar sem medida.', fonte: 'Santo Agostinho' },
  {
    texto:
      'Entre o estímulo e a resposta há um espaço; nesse espaço está a nossa liberdade.',
    fonte: 'Viktor Frankl',
  },
  { texto: 'Nada é mais poderoso do que o hábito.', fonte: 'Ovídio' },
  {
    texto: 'O homem feliz é aquele que confia na sua própria conduta.',
    fonte: 'Platão',
  },
  { texto: 'Começar já é metade de toda ação.', fonte: 'Pitágoras' },
  { texto: 'Penso, logo existo.', fonte: 'René Descartes' },
  {
    texto:
      'A vida só pode ser compreendida olhando para trás, mas só pode ser vivida olhando para a frente.',
    fonte: 'Søren Kierkegaard',
  },
  {
    texto: 'Só sei que nada sei.',
    fonte: 'Sócrates',
  },
  {
    texto: 'O que não me mata me fortalece.',
    fonte: 'Friedrich Nietzsche',
  },
  {
    texto:
      'A mente que se abre a uma nova ideia jamais volta ao tamanho original.',
    fonte: 'Albert Einstein',
  },
  {
    texto: 'A imaginação é mais importante que o conhecimento.',
    fonte: 'Albert Einstein',
  },
  {
    texto: 'Seja a mudança que você quer ver no mundo.',
    fonte: 'Mahatma Gandhi',
  },
  {
    texto: 'Tenho a impressão de que o sucesso vem para quem faz o que gosta.',
    fonte: 'Steve Jobs',
  },
  {
    texto: 'A simplicidade é a sofisticação máxima.',
    fonte: 'Leonardo da Vinci',
  },
  {
    texto: 'O futuro pertence àqueles que acreditam na beleza dos seus sonhos.',
    fonte: 'Eleanor Roosevelt',
  },
  {
    texto: 'Na vida, não existe nada a temer, apenas a ser compreendido.',
    fonte: 'Marie Curie',
  },
  {
    texto: 'Nunca é tarde demais para ser o que você poderia ter sido.',
    fonte: 'George Eliot',
  },
  {
    texto: 'O que fazemos repetidamente é o que somos.',
    fonte: 'Will Durant',
  },
  {
    texto: 'Faça ou não faça. Tentativa não há.',
    fonte: 'Mestre Yoda, O Império Contra-Ataca',
  },
  {
    texto:
      'Carpe diem. Aproveitem o dia, rapazes. Façam das suas vidas algo extraordinário.',
    fonte: 'Sociedade dos Poetas Mortos',
  },
  {
    texto: 'Não deixe ninguém dizer que você não pode fazer uma coisa.',
    fonte: 'À Procura da Felicidade',
  },
  {
    texto:
      'A vida é como uma caixa de chocolates: você nunca sabe o que vai encontrar.',
    fonte: 'Forrest Gump',
  },
  {
    texto:
      'Não importa o quanto você bate, mas o quanto aguenta apanhar e continuar.',
    fonte: 'Rocky Balboa',
  },
  {
    texto: 'Por que caímos? Para aprender a nos levantar.',
    fonte: 'Batman Begins',
  },
  {
    texto: 'O passado pode doer. Mas você pode fugir dele ou aprender com ele.',
    fonte: 'O Rei Leão',
  },
  {
    texto: 'Grandes poderes trazem grandes responsabilidades.',
    fonte: 'Homem-Aranha',
  },
  {
    texto: 'Só temos de decidir o que fazer com o tempo que nos é dado.',
    fonte: 'O Senhor dos Anéis',
  },
  {
    texto: 'Continue a nadar.',
    fonte: 'Dory, Procurando Nemo',
  },
  {
    texto:
      'Às vezes são as pessoas de quem ninguém espera nada que fazem as coisas que ninguém imagina.',
    fonte: 'O Jogo da Imitação',
  },
  {
    texto:
      'A esperança é uma coisa boa, talvez a melhor das coisas. E as coisas boas nunca morrem.',
    fonte: 'Um Sonho de Liberdade',
  },
];

// Almeida Revista e Corrigida. Só versículos conferidos palavra por palavra;
// melhor poucos certos do que um texto inventado.
const BIBLIA = [
  {
    texto: 'Posso todas as coisas naquele que me fortalece.',
    fonte: 'Filipenses 4:13',
  },
  { texto: 'O Senhor é o meu pastor; nada me faltará.', fonte: 'Salmos 23:1' },
  {
    texto:
      'Não to mandei eu? Esforça-te e tem bom ânimo; não temas, nem te espantes, porque o Senhor, teu Deus, é contigo, por onde quer que andares.',
    fonte: 'Josué 1:9',
  },
  {
    texto:
      'Não temas, porque eu sou contigo; não te assombres, porque eu sou teu Deus; eu te esforço, e te ajudo, e te sustento com a destra da minha justiça.',
    fonte: 'Isaías 41:10',
  },
  {
    texto:
      'E sabemos que todas as coisas contribuem juntamente para o bem daqueles que amam a Deus, daqueles que são chamados por seu decreto.',
    fonte: 'Romanos 8:28',
  },
  {
    texto:
      'Que diremos, pois, a estas coisas? Se Deus é por nós, quem será contra nós?',
    fonte: 'Romanos 8:31',
  },
  {
    texto:
      'Deus é o nosso refúgio e fortaleza, socorro bem presente na angústia.',
    fonte: 'Salmos 46:1',
  },
  {
    texto:
      'Confia no Senhor de todo o teu coração e não te estribes no teu próprio entendimento.',
    fonte: 'Provérbios 3:5',
  },
  {
    texto:
      'Confia ao Senhor as tuas obras, e teus pensamentos serão estabelecidos.',
    fonte: 'Provérbios 16:3',
  },
  {
    texto: 'Entrega o teu caminho ao Senhor; confia nele, e ele tudo fará.',
    fonte: 'Salmos 37:5',
  },
  {
    texto:
      'Vinde a mim, todos os que estais cansados e oprimidos, e eu vos aliviarei.',
    fonte: 'Mateus 11:28',
  },
  {
    texto: 'Este é o dia que fez o Senhor; regozijemo-nos e alegremo-nos nele.',
    fonte: 'Salmos 118:24',
  },
  {
    texto:
      'As misericórdias do Senhor são a causa de não sermos consumidos, porque as suas misericórdias não têm fim; novas são cada manhã; grande é a tua fidelidade.',
    fonte: 'Lamentações 3:22-23',
  },
  {
    texto:
      'Porque eu bem sei os pensamentos que penso de vós, diz o Senhor; pensamentos de paz e não de mal, para vos dar o fim que esperais.',
    fonte: 'Jeremias 29:11',
  },
  {
    texto:
      'Levantarei os meus olhos para os montes, de onde vem o meu socorro. O meu socorro vem do Senhor, que fez o céu e a terra.',
    fonte: 'Salmos 121:1-2',
  },
  {
    texto:
      'Mas os que esperam no Senhor renovarão as suas forças e subirão com asas como águias; correrão e não se cansarão; caminharão e não se fatigarão.',
    fonte: 'Isaías 40:31',
  },
  {
    texto:
      'Porque Deus não nos deu o espírito de temor, mas de fortaleza, e de amor, e de moderação.',
    fonte: '2 Timóteo 1:7',
  },
  {
    texto:
      'Vós sois a luz do mundo; não se pode esconder uma cidade edificada sobre um monte.',
    fonte: 'Mateus 5:14',
  },
  {
    texto:
      'Pedi, e dar-se-vos-á; buscai e encontrareis; batei, e abrir-se-vos-á.',
    fonte: 'Mateus 7:7',
  },
  {
    texto:
      'E não nos cansemos de fazer o bem, porque a seu tempo ceifaremos, se não houvermos desfalecido.',
    fonte: 'Gálatas 6:9',
  },
  {
    texto:
      'O Senhor é a minha luz e a minha salvação; a quem temerei? O Senhor é a força da minha vida; de quem me recearei?',
    fonte: 'Salmos 27:1',
  },
  {
    texto:
      'Não estejais inquietos por coisa alguma; antes, as vossas petições sejam em tudo conhecidas diante de Deus, pela oração e súplica, com ação de graças.',
    fonte: 'Filipenses 4:6',
  },
  {
    texto:
      'E a paz de Deus, que excede todo o entendimento, guardará o vosso coração e os vossos sentimentos em Cristo Jesus.',
    fonte: 'Filipenses 4:7',
  },
  {
    texto:
      'Ora, a fé é o firme fundamento das coisas que se esperam e a prova das coisas que se não veem.',
    fonte: 'Hebreus 11:1',
  },
  {
    texto:
      'Tudo tem o seu tempo determinado, e há tempo para todo o propósito debaixo do céu.',
    fonte: 'Eclesiastes 3:1',
  },
  {
    texto:
      'O coração alegre serve de bom remédio, mas o espírito abatido virá a secar os ossos.',
    fonte: 'Provérbios 17:22',
  },
  {
    texto: 'Os que semeiam em lágrimas segarão com alegria.',
    fonte: 'Salmos 126:5',
  },
  {
    texto:
      'Torre forte é o nome do Senhor; para ela correrá o justo e estará em alto refúgio.',
    fonte: 'Provérbios 18:10',
  },
  {
    texto:
      'Deixo-vos a paz, a minha paz vos dou; não vo-la dou como o mundo a dá. Não se turbe o vosso coração, nem se atemorize.',
    fonte: 'João 14:27',
  },
  {
    texto:
      'Tenho-vos dito isso, para que em mim tenhais paz; no mundo tereis aflições, mas tende bom ânimo; eu venci o mundo.',
    fonte: 'João 16:33',
  },
  {
    texto:
      'Não vos inquieteis, pois, pelo dia de amanhã, porque o dia de amanhã cuidará de si mesmo. Basta a cada dia o seu mal.',
    fonte: 'Mateus 6:34',
  },
  {
    texto:
      'Provai e vede que o Senhor é bom; bem-aventurado o homem que nele confia.',
    fonte: 'Salmos 34:8',
  },
  {
    texto:
      'Sobre tudo o que se deve guardar, guarda o teu coração, porque dele procedem as saídas da vida.',
    fonte: 'Provérbios 4:23',
  },
  {
    texto:
      'Esforçai-vos e animai-vos; não temais, nem vos espanteis diante deles, porque o Senhor, teu Deus, é o que vai contigo; não te deixará, nem te desamparará.',
    fonte: 'Deuteronômio 31:6',
  },
  {
    texto:
      'Lança o teu cuidado sobre o Senhor, e ele te susterá; nunca permitirá que o justo seja abalado.',
    fonte: 'Salmos 55:22',
  },
  {
    texto:
      'Assim resplandeça a vossa luz diante dos homens, para que vejam as vossas boas obras e glorifiquem o vosso Pai, que está nos céus.',
    fonte: 'Mateus 5:16',
  },
  {
    texto: 'Todas as vossas coisas sejam feitas com caridade.',
    fonte: '1 Coríntios 16:14',
  },
  {
    texto:
      'A resposta branda desvia o furor, mas a palavra dura suscita a ira.',
    fonte: 'Provérbios 15:1',
  },
  {
    texto:
      'Deleita-te também no Senhor, e ele te concederá o que deseja o teu coração.',
    fonte: 'Salmos 37:4',
  },
  { texto: 'Porque para Deus nada é impossível.', fonte: 'Lucas 1:37' },
];

export const TIPOS_FRASE = ['filosofia', 'biblia'];

export const FRASES = [
  ...FILOSOFIA.map(frase => ({ ...frase, tipo: 'filosofia' })),
  ...BIBLIA.map(frase => ({ ...frase, tipo: 'biblia' })),
];

// tipo desconhecido cai na filosofia (o padrão de sempre)
export const frasesDe = (tipo = 'filosofia') => {
  const certo = TIPOS_FRASE.includes(tipo) ? tipo : 'filosofia';
  return FRASES.filter(frase => frase.tipo === certo);
};

// dia do ano → a mesma frase para todo mundo, o dia inteiro.
// `passo` anda para a próxima ("Mais uma" do Meu Painel 3; só na sessão).
export const fraseDoDia = (
  date = new Date(),
  tipo = 'filosofia',
  passo = 0
) => {
  const lista = frasesDe(tipo);
  const inicio = new Date(date.getFullYear(), 0, 0);
  const dia = Math.floor((date - inicio) / 86400000);
  return lista[(dia + passo) % lista.length];
};
