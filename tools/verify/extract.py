"""usage: extract.py TREE IN OUT : IN with the private functions compared exhaustively, verbatim from a tree, at its EXTRACTED mark."""
import re,sys
T,I,O=sys.argv[1:4]; U=T+'/src/ui_workspace/'
L=[(U+'application/private/ui/down_menu_clip.hats','tab_pane_shift_down'),
(U+'application/private/ui/open_general_context.hats','tab_pane_shift_r'),
(U+'application/private/ui/open_general_context.hats','tab_pane_move_in'),
(U+'application/private/ui/open_general_context.hats','tab_pane_move'),
(U+'render/private/ui_render/doc_buf_push_slice.hats','skip_spaces_m'),
(U+'render/private/ui_render/draw_leaf_styled.hats','quote_prefix_in'),
(T+'/src/mem.dats','fit')]
r=[]
for f,n in L:
    t=open(f).read(); m=re.search(r'^(?:fun|fn|fnx) %s\b.*?(?=\n\n(?:\(\*|fun |fn |fnx |implement |%%\{|extern |typedef )|\Z)'%n,t,re.S|re.M); assert m,(f,n)
    r.append(m.group(0))
t=open(I).read(); n=re.subn(r'\(\*EXTRACTED:.*?\*\)',lambda _:'\n\n'.join(r)+'\n',t); assert n[1]==1
open(O,'w').write(n[0])
