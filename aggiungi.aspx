<%@ Page Language="VB" AutoEventWireup="false" CodeFile="aggiungi.aspx.vb" Inherits="aggiungi" %>

<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">

<html xmlns="http://www.w3.org/1999/xhtml" >
<head runat="server">
    <title>Inserimento nel carrello...</title>
</head>

<body>
<script>
  // Redirect client-side: consente ai pixel di partire prima del cambio pagina
  window.location.replace("carrello.aspx");
</script>

    <form id="form1" runat="server">
        <div>
            <!-- Pagina "di passaggio": fa solo logica server e poi redirect al carrello -->
        </div>
    </form>
</body>
</html>
