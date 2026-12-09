package feed
import("testing";"io.github.fu5502/media_library/internal/account";"io.github.fu5502/media_library/internal/db";"io.github.fu5502/media_library/internal/userdata";"io.github.fu5502/media_library/internal/vault")
func TestAccountFeedPaginationAndReset(t *testing.T) {
 dir:=t.TempDir();v,err:=vault.Open(dir,"");if err!=nil{t.Fatal(err)}
 store,err:=db.Open(dir,v);if err!=nil{t.Fatal(err)};defer store.Close()
 if _,err=store.DB().Exec("INSERT INTO accounts(id,username,password_salt,password_hash,created_at,updated_at) VALUES ('a','alice','s','h',1,1),('b','bob','s','h',1,1)");err!=nil{t.Fatal(err)}
 a:=&account.Principal{AccountID:"a"};b:=&account.Principal{AccountID:"b"}
 ud:=userdata.NewService(store,nil);svc:=NewService(store,ud)
 for _,key:=range []string{"one","two"}{if _,err:=ud.AddFavorite(a,key);err!=nil{t.Fatal(err)}}
 page,err:=svc.GetChanges(a,0,1);if err!=nil||!page.HasMore||page.NextSinceSeq!=1{t.Fatal(page,err)}
 page,err=svc.GetChanges(a,1,1);if err!=nil||page.HasMore||page.Changes[0].EntityID!="two"{t.Fatal(page,err)}
 page,err=svc.GetChanges(b,0,10);if err!=nil||page.LatestSeq!=0||len(page.Changes)!=0{t.Fatal(page,err)}
 page,err=svc.GetChanges(b,2,10);if err!=nil||!page.ResetRequired{t.Fatal(page,err)}
}
