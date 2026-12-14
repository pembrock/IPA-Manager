#include <stdio.h>
#include <stdlib.h>
#include <libimobiledevice/libimobiledevice.h>
#include <libimobiledevice/lockdown.h>
#include <usbmuxd.h>
#include <plist/plist.h>
/* Read-only with respect to pairing: never call the automatic pairing handshake. */
int main(void) {
    usbmuxd_device_info_t *devices = NULL;
    int n = usbmuxd_get_device_list(&devices), usb = 0;
    const char *udid = NULL;
    for(int i=0;i<n;i++) if(devices[i].conn_type == CONNECTION_TYPE_USB) { usb++; udid=devices[i].udid; }
    if(usb!=1) { printf("Expected one USB device, found %d (list status %d)\n",usb,n); return 2; }
    char *data=NULL; uint32_t size=0; plist_t record=NULL, value=NULL;
    if(usbmuxd_read_pair_record(udid,&data,&size)!=0 || !data) { puts("No readable existing record"); return 2; }
    plist_from_memory(data,size,&record,NULL);
    free(data);
    const char *host=record?plist_get_string_ptr(plist_dict_get_item(record,"HostID"),NULL):NULL;
    if(!host || !*host) { puts("No existing HostID"); return 2; }
    idevice_t device=NULL; lockdownd_client_t client=NULL;
    if(idevice_new_with_options(&device,udid,IDEVICE_LOOKUP_USBMUX)!=0) return 2;
    int r=lockdownd_client_new(device,&client,"IPAManagerReadOnlyProbe");
    printf("client_new=%d\n",r);
    if(!r) {
        r=lockdownd_start_session(client,host,NULL,NULL);
        printf("start_session=%d\n",r);
        if(!r) {
            r=lockdownd_get_value(client,NULL,"DeviceName",&value);
            printf("device_name=%d has_value=%d\n", r, value != NULL);
            int name_ok = r == 0 && value != NULL;
            plist_free(value);
            value = NULL;
            r = lockdownd_get_value(client, NULL, "ProductVersion", &value);
            printf("product_version=%d has_value=%d\n", r, value != NULL);
            if (!name_ok || r != 0 || !value)
                r = -1;
        }
        lockdownd_client_free(client);
    }
    plist_free(value); plist_free(record); idevice_free(device); usbmuxd_device_list_free(&devices);
    return r!=0;
}
