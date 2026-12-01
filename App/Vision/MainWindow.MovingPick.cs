using System;
using System.Windows;

namespace PlateVision50;

public partial class MainWindow
{
    private void OpenMovingPick_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            new MovingPickWindow { Owner = this }.ShowDialog();
        }
        catch (Exception ex)
        {
            StatusText.Text = "Moving pick setup failed: " + ex.Message;
        }
    }
}
