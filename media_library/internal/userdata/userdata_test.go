package userdata
import("errors";"testing";"io.github.fu5502/media_library/internal/account")
func TestAccountPersonalData(t *testing.T){
 _,_,svc:=openUserdataTestService(t)
 a:=&account.Principal{AccountID:"acc1"};b:=&account.Principal{AccountID:"acc2"}
 if _,err:=svc.AddFavorite(a,"work");err!=nil{t.Fatal(err)}
 if v,err:=svc.ListFavorites(b);err!=nil||len(v)!=0{t.Fatal(v,err)}
 if err:=svc.RemoveFavorite(a,"work");err!=nil{t.Fatal(err)}
 if _,err:=svc.UpsertProgress(a,UpsertProgressRequest{WorkKey:"work", PositionMs:42});err!=nil{t.Fatal(err)}
 if v,err:=svc.ListProgress(b,"",100,0);err!=nil||len(v)!=0{t.Fatal(v,err)}
 if err:=svc.HideFromContinue(a,"work");err!=nil{t.Fatal(err)}
 if v,err:=svc.ListContinueWatching(a,100);err!=nil||len(v)!=0{t.Fatal(v,err)}
 if err:=svc.DeleteProgress(a,"work");err!=nil{t.Fatal(err)}
 l,err:=svc.CreateList(a,CreateListRequest{Title:"Private"});if err!=nil{t.Fatal(err)}
 if _,err:=svc.AddListEntry(b,l.ID,AddListEntryRequest{WorkKey:"work"});!errors.Is(err,ErrNotFound){t.Fatal(err)}
 if _,err:=svc.GetList(b,l.ID);!errors.Is(err,ErrNotFound){t.Fatal(err)}
 if err:=svc.DeleteList(b,l.ID);!errors.Is(err,ErrNotFound){t.Fatal(err)}
 if err:=svc.DeleteList(a,l.ID);err!=nil{t.Fatal(err)}
}
