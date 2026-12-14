using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Forms;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
class Miogames {
 [STAThread] static void Main() {
  bool owned;
  using(var mutex=new Mutex(true,"Local\\MiogamesLauncher",out owned)) {
   if(!owned){MessageBox.Show("Miogames is already open.","Miogames");return;}
   string root=AppDomain.CurrentDomain.BaseDirectory;
   try {
    Environment.SetEnvironmentVariable("TEMP",@"E:\Neptune-Custom\temp");
    Environment.SetEnvironmentVariable("TMP",@"E:\Neptune-Custom\temp");
    using(var runspace=RunspaceFactory.CreateRunspace()) {
     runspace.ApartmentState=ApartmentState.STA;
     runspace.ThreadOptions=PSThreadOptions.UseCurrentThread;
     runspace.Open();Runspace.DefaultRunspace=runspace;
     using(var shell=PowerShell.Create()) {
      shell.Runspace=runspace;
      shell.AddCommand(Path.Combine(root,@"source\Miogames.ps1"));shell.Invoke();
      if(shell.HadErrors){File.WriteAllText(Path.Combine(root,@"logs\host-errors.log"),String.Join(Environment.NewLine,shell.Streams.Error));}
     }
    }
   } catch(Exception e){MessageBox.Show(e.Message,"Miogames");}
  }
 }
}
