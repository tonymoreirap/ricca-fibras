-- E-mails mais legíveis: logo maior com borda dourada, endereço do salão como link claro
-- (o Gmail deixava azul sobre o marrom), textos pequenos mais escuros e maiores.
-- Idempotente: se já aplicado, os trechos não são encontrados e nada muda.
do $mig$
declare r record; d text;
begin
  for r in select p.oid from pg_proc p
           where p.pronamespace = 'interno'::regnamespace
             and (p.prosrc like '%#8d7867%' or p.prosrc like '%#9c8a7a%' or p.prosrc like '%76px%') loop
    d := pg_get_functiondef(r.oid);
    d := replace(d, '#8d7867', '#6b584a');
    d := replace(d, '#9c8a7a', '#6b5a4c');
    -- logo da marca: 76px -> 108px, borda dourada
    d := replace(d, $a$width="76" height="76" alt="%s" style="display:block;margin:0 auto;width:76px;height:76px;border-radius:50%%;border:1px solid #6b5236;$a$,
                    $a$width="108" height="108" alt="%s" style="display:block;margin:0 auto;width:108px;height:108px;border-radius:50%%;border:2px solid #c9a462;$a$);
    d := replace(d, $a$width:76px;height:76px;line-height:76px;border-radius:50%%;border:1px solid #6b5236;background:#2a1c14;font-family:Georgia,''Times New Roman'',serif;font-size:28px;$a$,
                    $a$width:108px;height:108px;line-height:108px;border-radius:50%%;border:2px solid #c9a462;background:#2a1c14;font-family:Georgia,''Times New Roman'',serif;font-size:38px;$a$);
    -- nome e endereço
    d := replace(d, $a$font-size:23px;line-height:1.2;color:#f3e0b8;letter-spacing:.3px;">%4$s</div>$a$,
                    $a$font-size:27px;line-height:1.2;color:#f3e0b8;letter-spacing:.3px;">%4$s</div>$a$);
    d := replace(d, $a$<div style="margin-top:6px;font-family:Arial,Helvetica,sans-serif;font-size:12px;color:#b59f84;letter-spacing:.4px;">%5$s</div>$a$,
                    $a$<div style="margin-top:8px;font-family:Arial,Helvetica,sans-serif;font-size:15px;"><a href="https://%5$s" style="color:#f0d9a4;text-decoration:none;">%5$s</a></div>$a$);
    -- rodapé
    d := replace(d, 'font-size:12px;line-height:1.6;color:#6b584a;', 'font-size:13px;line-height:1.6;color:#6b584a;');
    d := replace(d, 'font-size:11px;line-height:1.6;color:#6b5a4c;">', 'font-size:12px;line-height:1.6;color:#6b5a4c;">');
    d := replace(d, '<a href="https://tonsdellas.com.br" style="color:#6b5a4c;">', '<a href="https://tonsdellas.com.br" style="color:#6b4f2a;text-decoration:underline;">');
    execute d;
  end loop;
  if position('width="108"' in pg_get_functiondef('interno.email_moldura(public.empresas,text,text,text,text,text,text)'::regprocedure)) = 0 then
    raise exception 'email_moldura não foi atualizada';
  end if;
end
$mig$;
