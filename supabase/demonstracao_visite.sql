-- Renomeia o salão de demonstração: demo.tonsdellas.com.br -> visite.tonsdellas.com.br
-- e troca o nome "Studio Demo" por "Studio Tons". Idempotente.
update public.empresas
set slug = 'visite',
    nome = 'Studio Tons',
    config = config || jsonb_build_object(
      'titulo', 'Studio Tons: unhas com a sua cara.',
      'contato', 'Equipe Tons Dellas')
where slug = 'demo'
  and not exists (select 1 from public.empresas x where x.slug = 'visite');
